"""Compare adjacent regular seasons of the same quarterback on each engine and in NFL data."""
import argparse
from collections import Counter, defaultdict
from datetime import date
import json
from pathlib import Path
from statistics import mean, median
from tempfile import TemporaryDirectory

from compare_nfl_quarterback_careers import rows


ATTEMPT_THRESHOLDS = (100, 200, 350)
AGE_BANDS = [(22, 24), (25, 27), (28, 30), (31, 33), (34, 36)]
SEEDS = {39011, 39013, 39017, 39019, 39023, 39029}
SEASONS = 9


def numeric(value):
    return int(float(value)) if value else 0


def age_band(age):
    return next((f"{low}-{high}" for low, high in AGE_BANDS if low <= age <= high), None)


def any_a(attempts, yards, touchdowns, picks, sacks, lost):
    return (yards + 20 * touchdowns - 45 * picks - lost) / (attempts + sacks)


def distribution(samples):
    return {"n": len(samples), "mean": round(mean(samples), 4) if samples else None,
            "median": round(median(samples), 4) if samples else None}


def adjacent(records, season_years, age_advance=0):
    pairs, opportunities = defaultdict(list), Counter()
    for (seed, player, year), prev in records.items():
        band = age_band(prev["age"] + age_advance)
        if not band or (seed, year + 1) not in season_years:
            continue
        opportunities[band] += 1
        current = records.get((seed, player, year + 1))
        if current:
            if current["age"] != prev["age"] + 1:
                raise ValueError(f"Age stepped incorrectly for {seed}, {player}, {year}")
            stayed = prev["clubs"] == current["clubs"] and len(prev["clubs"]) == 1
            pairs[band].append((seed, stayed, current["any_a"] - prev["any_a"]))
    report = {}
    for low, high in AGE_BANDS:
        band = f"{low}-{high}"
        observed = pairs[band]
        by_seed = defaultdict(list)
        for seed, _, change in observed:
            by_seed[seed].append(change)
        report[band] = {
            "all": distribution([change for _, _, change in observed]),
            "stayed": distribution([change for _, stayed, change in observed if stayed]),
            "changed_or_split": distribution([change for _, stayed, change in observed if not stayed]),
            "qualifiers_with_next_year_observed": opportunities[band],
            "mean_by_career": {seed: round(mean(values), 4) for seed, values in sorted(by_seed.items())}
        }
    return report


def engine(paths):
    by_threshold = {threshold: {} for threshold in ATTEMPT_THRESHOLDS}
    qual, covered, season_years = by_threshold[200], set(), set()
    categories, rounds = defaultdict(list), Counter()
    grade_changes = defaultdict(lambda: defaultdict(list))
    games = 0
    for path in paths:
        for line in path.read_text().splitlines():
            season = json.loads(line)
            seed, year, offset = season["seed"], season["year"], season["offset"]
            if (seed, offset) in covered or season["games"] != 272:
                raise ValueError(f"Unexpected season {seed} {offset}")
            covered.add((seed, offset))
            season_years.add((seed, year))
            games += season["games"]
            for row in season["passers"]:
                band = age_band(row["age"])
                start, end, annual = row.get("openingOverall"), row["closingOverall"], row.get("afterAnnualOverall")
                if band and start is not None and start >= 78 and annual is not None:
                    grade_changes[band]["during_season"].append(end - start)
                    grade_changes[band]["after_annual_work"].append(annual - end)
                    grade_changes[band]["total"].append(annual - start)
                if row["attempts"] < min(ATTEMPT_THRESHOLDS):
                    continue
                key = seed, row["id"], year
                if key in by_threshold[min(ATTEMPT_THRESHOLDS)] or not row["clubs"]:
                    raise ValueError(f"Duplicate or clubless qualified passer {key}")
                efficiency = any_a(row["attempts"], row["passingYards"], row["passingTD"],
                                   row["interceptions"], row["sacks"], row["sackYards"])
                latter = {"age": row["age"], "any_a": efficiency, "clubs": row["clubs"],
                          "attempts": row["attempts"], "openingOverall": start}
                for threshold, cohorts in by_threshold.items():
                    if row["attempts"] >= threshold:
                        cohorts[key] = latter
                if offset and row["attempts"] >= 200:
                    category = "rookie" if row["rookie"] else "veteran"
                    categories[category].append(efficiency)
                    if row["rookie"]:
                        rounds[str(row.get("draftRound") or "undrafted")] += 1
    expected = {(seed, offset) for seed in SEEDS for offset in range(SEASONS)}
    if covered != expected:
        raise ValueError(f"Unexpected career seasons. Missing {expected-covered}. Extra {covered-expected}")
    return {"games": games, "qualified_player_seasons": len(qual), "age_bands": adjacent(qual, season_years, age_advance=1),
            "age_bands_by_prior_age": adjacent(qual, season_years),
            "young_qualification_sensitivity": {threshold: adjacent(cohort, season_years, age_advance=1)["22-24"]
                                                for threshold, cohort in by_threshold.items()},
            "rookie_veteran": {key: distribution(values) for key, values in categories.items()},
            "rookie_draft_rounds": dict(rounds),
            "qualifying_rookies_per_nonopening_season": round(len(categories["rookie"]) / (len(SEEDS) * (SEASONS - 1)), 4),
            "grade_change_opening_78_plus": {band: {key: distribution(values) for key, values in group.items()}
                                             for band, group in grade_changes.items()}}


def nfl(cache, start=2001, end=2024):
    identities = {p["gsis_id"]: p for p in rows(cache, "players", "players.csv") if p["gsis_id"]}
    qualifying, calendar_age, modern, season_years = {}, {}, defaultdict(list), set()
    missing_age = []
    for year in range(start, end + 1):
        season_years.add((0, year))
        opening = date(year, 9, 1)
        for row in rows(cache, "stats_player", f"stats_player_reg_{year}.csv"):
            if int(row["season"]) != year or row["season_type"] != "REG":
                raise ValueError(f"Expected regular season data for {year}")
            attempts = numeric(row["attempts"])
            if attempts < 200:
                continue
            player = row["player_id"]
            identity = identities.get(player, {})
            if not identity.get("birth_date"):
                missing_age.append((player, year))
                continue
            born = date.fromisoformat(identity["birth_date"])
            age = opening.year - born.year - ((opening.month, opening.day) < (born.month, born.day))
            key = 0, player, year
            if key in qualifying:
                raise ValueError(f"Duplicate qualifying NFL season {key}")
            # The NFL source records sack yards as a negative change from the line of scrimmage.
            signed_loss = numeric(row["sack_yards_lost"])
            if signed_loss > 0:
                raise ValueError(f"Expected non-positive NFL sack yardage {key}")
            efficiency = any_a(attempts, numeric(row["passing_yards"]), numeric(row["passing_tds"]),
                               numeric(row["passing_interceptions"]), numeric(row["sacks_suffered"]),
                               -signed_loss)
            club = row.get("team") or row.get("recent_team") or ""
            qualifying[key] = {"age": age, "any_a": efficiency, "clubs": club.split(",") if club else []}
            calendar_age[key] = {**qualifying[key], "age": year - born.year}
            if year >= 2021 and identity.get("rookie_season"):
                category = "rookie" if year == numeric(identity["rookie_season"]) else "veteran"
                modern[category].append(efficiency)
    all_years = adjacent(qualifying, season_years)
    recent = adjacent({key: row for key, row in qualifying.items() if key[-1] >= 2011}, season_years)
    return {"age_september_1": {"2001-24": all_years, "2011-24": recent},
            "age_december_31": {"2001-24": adjacent(calendar_age, season_years),
                                "2011-24": adjacent({key: row for key, row in calendar_age.items()
                                                     if key[-1] >= 2011}, season_years)},
            "destination_age_september_1": {
                "2001-24": adjacent(qualifying, season_years, age_advance=1),
                "2011-24": adjacent({key: row for key, row in qualifying.items() if key[-1] >= 2011},
                                    season_years, age_advance=1)},
            "destination_age_december_31": {
                "2001-24": adjacent(calendar_age, season_years, age_advance=1),
                "2011-24": adjacent({key: row for key, row in calendar_age.items() if key[-1] >= 2011},
                                    season_years, age_advance=1)},
            "nfl_club_field_is_last_team_listed": True,
            "qualified_player_seasons_with_age": len(qualifying),
            "missing_birth_dates": missing_age,
            "2021-24_rookie_veteran": {key: distribution(values) for key, values in modern.items()},
            "qualifying_rookies_per_2021-24_season": round(len(modern["rookie"]) / 4, 4)}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine_files", nargs="*", type=Path)
    args = cli.parse_args()
    if args.engine_files:
        report = engine(args.engine_files)
    else:
        with TemporaryDirectory() as temp:
            report = nfl(Path(temp))
    print(json.dumps(report, indent=2, sort_keys=True))
