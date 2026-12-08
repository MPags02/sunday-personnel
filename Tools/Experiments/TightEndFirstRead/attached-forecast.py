import json
import random
import statistics
import sys
from pathlib import Path


AUDIENCES = ("rival", "gm")
RATINGS = ("baseline", "elite")
COHORTS = {"original": range(32701, 32732, 2), "heldOut": range(32733, 32764, 2)}


def load(path):
    rows = {}
    for line in Path(path).read_text().splitlines():
        row = json.loads(line)
        key = row["audience"], row["seed"], row["rating"]
        if key in rows:
            raise ValueError(f"Repeated calendar {key} in {path}")
        fixtures = tuple((game["id"], game["player"]) for game in row["fixtures"])
        if len(fixtures) != 17 or len({game for game, _ in fixtures}) != 17:
            raise ValueError(f"Incomplete season for {key} in {path}")
        rows[key] = row, fixtures
    expected = {
        (audience, seed, rating)
        for audience in AUDIENCES
        for seeds in COHORTS.values()
        for seed in seeds
        for rating in RATINGS
    }
    if rows.keys() != expected:
        raise ValueError(f"Missing or unexpected calendar in {path}")
    return rows


def metrics(row):
    outcome = row["outcome"]
    games = len(row["fixtures"])
    bands = row["passes"].values()
    calls = sum(group["called"] for group in bands)
    targeted = sum(group["targetedPasses"] for group in bands)
    if calls == 0 or targeted == 0:
        raise ValueError(f"No passes on {row['audience']} calendar {row['seed']}")
    return {
        "appearancePctOfPassCalls": 100 * sum(group["onField"] for group in bands) / calls,
        "firstTargetSharePct": 100 * sum(group["playerFirstTargets"] for group in bands) / targeted,
        "sacksPer100PassCalls": 100 * sum(group["sacks"] for group in bands) / calls,
        "targetsPerGame": outcome["targets"] / games,
        "catchesPerGame": outcome["catches"] / games,
        "receivingYardsPerGame": outcome["receivingYards"] / games,
        "touchdownsPerGame": outcome["touchdowns"] / games,
        "offensePointsPerGame": outcome["teamPoints"] / games,
        "pointMarginPerGame": (outcome["teamPoints"] - outcome["opponentPoints"]) / games,
        "winsWithHalfCreditForTies": outcome["wins"] + outcome["ties"] / 2,
    }


def interval(differences):
    randomizer = random.Random(327)
    means = sorted(
        statistics.fmean(randomizer.choices(differences, k=len(differences)))
        for _ in range(5000)
    )
    return {
        "mean": round(statistics.fmean(differences), 4),
        "calendarBootstrap95Pct": [round(means[124], 4), round(means[4874], 4)],
    }


def compare(before, after):
    report = {}
    for label, seeds in COHORTS.items():
        report[label] = {}
        for audience in AUDIENCES:
            comparisons = {}
            for seed in seeds:
                base_key = audience, seed, "baseline"
                elite_key = audience, seed, "elite"
                old_base, fixtures = before[base_key]
                old_elite, old_elite_fixtures = before[elite_key]
                new_base, new_base_fixtures = after[base_key]
                new_elite, new_elite_fixtures = after[elite_key]
                if fixtures != old_elite_fixtures or fixtures != new_base_fixtures or fixtures != new_elite_fixtures:
                    raise ValueError(f"Calendar or starter differs for {audience} seed {seed}")
                old_base, old_elite = metrics(old_base), metrics(old_elite)
                new_base, new_elite = metrics(new_base), metrics(new_elite)
                for metric in old_base:
                    old_gap = old_elite[metric] - old_base[metric]
                    new_gap = new_elite[metric] - new_base[metric]
                    comparisons.setdefault(metric, []).append((old_gap, new_gap, new_gap - old_gap,
                                                               old_base[metric], new_base[metric]))
            report[label][audience] = {
                metric: {
                    "eliteLiftBefore": round(statistics.fmean(before for before, _, _, _, _ in values), 4),
                    "eliteLiftAfter": round(statistics.fmean(after for _, after, _, _, _ in values), 4),
                    "pairedChangeInEliteLift": interval([change for _, _, change, _, _ in values]),
                    "baselineRatingBefore": round(statistics.fmean(before for _, _, _, before, _ in values), 4),
                    "baselineRatingAfter": round(statistics.fmean(after for _, _, _, _, after in values), 4),
                }
                for metric, values in comparisons.items()
            }
    return report


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: attached-forecast.py BEFORE_JSONL AFTER_JSONL")
    print(json.dumps(compare(load(sys.argv[1]), load(sys.argv[2])), indent=2, sort_keys=True))
