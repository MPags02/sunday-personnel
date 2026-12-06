"""Split adjacent-season ANY/A changes while preserving the published passer cohorts."""
import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from itertools import permutations
import json
from pathlib import Path
from random import Random
from statistics import mean, quantiles
from tempfile import TemporaryDirectory

from compare import age_band, any_a, engine, numeric, rows


NAMES = ("ANY/A", "Completions per attempt", "Yards per completion", "Touchdowns per attempt",
         "Interceptions per attempt", "Sack exposure", "Sack yardage")


def counts(row):
    return tuple(row[key] for key in
                 ("attempts", "completions", "passingYards", "passingTD", "interceptions", "sacks", "sackYards"))


def product_parts(before, after):
    """Average each factor's marginal change over the possible replacement orders."""
    terms = [0.0] * len(before)
    orders = list(permutations(range(len(before))))
    for order in orders:
        current = list(before)
        for index in order:
            other = 1
            for i, factor in enumerate(current):
                if i != index:
                    other *= factor
            terms[index] += (after[index] - current[index]) * other / len(orders)
            current[index] = after[index]
    return terms


def split(old, current):
    def rates(entry):
        attempts, completed, yards, scores, picks, sacks, losses = counts(entry)
        assert attempts >= completed > 0 and attempts + sacks > 0 and losses >= 0
        return (completed / attempts, yards / completed, 20 * scores / attempts,
                -45 * picks / attempts, attempts / (attempts + sacks), -losses / (attempts + sacks))

    c0, gain0, td0, int0, shares0, lost0 = rates(old)
    c1, gain1, td1, int1, shares1, lost1 = rates(current)
    completion, per_catch, yards_exposure = product_parts((c0, gain0, shares0), (c1, gain1, shares1))
    touchdown, td_exposure = product_parts((td0, shares0), (td1, shares1))
    interception, int_exposure = product_parts((int0, shares0), (int1, shares1))
    pieces = completion, per_catch, touchdown, interception, yards_exposure + td_exposure + int_exposure, lost1 - lost0
    def efficiency(entry):
        attempts, _, yards, scores, picks, sacks, lost = counts(entry)
        return any_a(attempts, yards, scores, picks, sacks, lost)
    result = efficiency(current) - efficiency(old)
    assert abs(sum(pieces) - result) < 1e-10
    return (result, *pieces)


def make_pairs(records, minimum, cluster):
    bands = defaultdict(list)
    for (seed, player, year), before in records.items():
        after = records.get((seed, player, year + 1))
        if not after or min(before["attempts"], after["attempts"]) < minimum:
            continue
        assert after["age"] == before["age"] + 1
        band = age_band(after["age"])
        if not band:
            continue
        changed = split(before, after)
        unit = seed if cluster == "career" else player
        bands[band].append((unit, changed))
        if band != "22-24":
            continue
        if before["clubs"] == after["clubs"] and len(before["clubs"]) == 1:
            bands["22-24 same club"].append((unit, changed))
            if before.get("openingDepth") == after.get("openingDepth") == 1:
                bands["22-24 same-club opening QB1 both years"].append((unit, changed))
        prior_stage = "rookie" if before.get("rookie") else "non-rookie"
        bands[f"22-24 after {prior_stage} season"].append((unit, changed))
    return bands


def estimate(pairs):
    rng = Random(390)
    clusters = defaultdict(list)
    for key, changes in pairs:
        clusters[key].append(changes)
    observed = [mean(metric) for metric in zip(*(value for _, value in pairs))]
    aggregated = [(len(group), [sum(metric) for metric in zip(*group)]) for group in clusters.values()]
    trials = []
    for _ in range(6000):
        sample = rng.choices(aggregated, k=len(aggregated))
        total_count = sum(number for number, _ in sample)
        trial = [sum(values[i] for _, values in sample) / total_count for i in range(len(NAMES))]
        trials.append(trial)
    intervals = [(q[4], q[194]) for values in zip(*trials) for q in [quantiles(values, n=200, method="inclusive")]]
    return {"n": len(pairs), "clusters": len(clusters),
            "components": {name: [round(point, 4), *[round(v, 4) for v in interval]]
                           for name, point, interval in zip(NAMES, observed, intervals)}}


def simulation(paths):
    previous_report = engine(paths)
    records = {}
    for path in paths:
        for line in path.read_text().splitlines():
            season = json.loads(line)
            for player in season["passers"]:
                key = (season["seed"], player["id"], season["year"])
                assert key not in records
                records[key] = player
    result = {}
    for threshold in (100, 200, 350):
        groups = make_pairs(records, threshold, "career")
        published = previous_report["young_qualification_sensitivity"][threshold]["all"]
        assert len(groups["22-24"]) == published["n"]
        assert round(mean(value[0] for _, value in groups["22-24"]), 4) == published["mean"]
        result[threshold] = {name: estimate(entries) for name, entries in groups.items()
                             if name.startswith("22-24") or threshold == 200}
    return result


def nfl(cache, season_range):
    identities = {row["gsis_id"]: row for row in rows(cache, "players", "players.csv") if row["gsis_id"]}
    def season(year):
        start = date(year, 9, 1)
        result = {}
        for row in rows(cache, "stats_player", f"stats_player_reg_{year}.csv"):
            assert row["season_type"] == "REG" and int(row["season"]) == year
            attempts = numeric(row["attempts"])
            if attempts < 200:
                continue
            player = row["player_id"]
            identity = identities.get(player, {})
            if not identity.get("birth_date"):
                continue
            born = date.fromisoformat(identity["birth_date"])
            age = start.year - born.year - ((start.month, start.day) < (born.month, born.day))
            clubs = row.get("team") or row.get("recent_team") or ""
            key = (0, player, year)
            assert key not in result
            result[key] = {"age": age, "attempts": attempts,
                           "completions": numeric(row["completions"]),
                           "passingYards": numeric(row["passing_yards"]),
                           "passingTD": numeric(row["passing_tds"]),
                           "interceptions": numeric(row["passing_interceptions"]),
                           "sacks": numeric(row["sacks_suffered"]),
                           "sackYards": -numeric(row["sack_yards_lost"]),
                           "clubs": clubs.split(",") if clubs else [],
                           "rookie": year == numeric(identity.get("rookie_season"))}
        return result
    with ThreadPoolExecutor(max_workers=6) as pool:
        records = {key: value for group in pool.map(season, season_range) for key, value in group.items()}
    return records


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--historical", type=Path, required=True)
    args.add_argument("--released", type=Path, required=True)
    args.add_argument("--nfl-reference", type=Path, required=True)
    options = args.parse_args()
    historical = simulation(sorted(options.historical.rglob("*.jsonl")))
    released = simulation(sorted(options.released.rglob("*.jsonl")))
    for cohort, n, any_a_mean in ((historical, 194, .4991), (released, 80, .5525)):
        observed = cohort[200]["22-24"]
        assert observed["n"] == n and observed["components"]["ANY/A"][0] == any_a_mean
    expected = json.loads(options.nfl_reference.read_text())["destination_age_september_1"]
    with TemporaryDirectory() as scratch:
        records = nfl(Path(scratch), range(2001, 2025))
    league = {}
    for beginning in (2001, 2011):
        period = f"{beginning}-24"
        cohort = {key: record for key, record in records.items() if key[-1] >= beginning}
        groups = make_pairs(cohort, 200, "player")
        for band, observed in groups.items():
            if band not in expected[period]:
                continue
            original = expected[period][band]["all"]
            assert len(observed) == original["n"], (period, band, len(observed), original["n"])
            assert round(mean(value[0] for _, value in observed), 4) == original["mean"], (period, band)
        league[period] = {name: estimate(entries) for name, entries in groups.items()}
    print(json.dumps({"historical": historical, "released": released, "NFL": league}, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
