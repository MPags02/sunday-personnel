"""Report official sack rates from the completed released #474 career replay."""

import argparse
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean

prior = run_path(str(Path(__file__).resolve().parents[1] / "RushingCareerDrift/compare-escape-careers.py"))
SEEDS, AGES = prior["SEEDS"], prior["AGES"]
load, paired_estimate = prior["load"], prior["paired_estimate"]
BLOCKERS = ("protection OT", "protection OG", "protection C")


def season_rates(row):
    opportunities = row["passAttempts"] + row["sacksTaken"]
    club_games = 2 * row["games"]
    charted = row["chartedDropbacks"]
    if not 0 < row["sacksTaken"] < opportunities or not 0 < charted == row["passSkills"]["passer"]["count"]:
        raise ValueError("Official or charted passer totals are invalid")
    return row["sacksTaken"] / opportunities, opportunities / club_games, row["sacksTaken"] / club_games


def exposure_split(before, after):
    old_rate, old_opportunities, old_sacks = season_rates(before)
    new_rate, new_opportunities, new_sacks = season_rates(after)
    volume = (new_opportunities - old_opportunities) * fmean((old_rate, new_rate))
    rate = (new_rate - old_rate) * fmean((old_opportunities, new_opportunities))
    if not isclose(volume + rate, new_sacks - old_sacks, abs_tol=1e-12):
        raise ValueError("Volume and rate must add to the change in sacks per club-game")
    return volume, rate


def skill_mean(rows, groups, skill):
    samples = [row["passSkills"][group] for row in rows for group in groups]
    count = sum(sample["count"] for sample in samples)
    if count <= 0:
        raise ValueError(f"No filmed samples for {groups}")
    return sum(sample[skill] for sample in samples) / count


def cell(result):
    low, high = result["interval"]
    return f'{result["mean"]:+.3f} [{low:+.3f}, {high:+.3f}]'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path, help="unpacked released #474 career trend cohorts")
    args = parser.parse_args()
    seasons = load(args.artifacts, "released-474")
    for season in seasons.values():
        season_rates(season)
    by_age = {age: [seasons[seed, age] for seed in SEEDS] for age in AGES}

    print("| Career season | Pass attempts | Sacks | Sack rate | Pass opportunities per club-game | Sacks per club-game | Charted samples per club-game |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    for age, rows in by_age.items():
        attempts = sum(row["passAttempts"] for row in rows)
        sacks = sum(row["sacksTaken"] for row in rows)
        club_games = 2 * sum(row["games"] for row in rows)
        opportunities = attempts + sacks
        charted = sum(row["chartedDropbacks"] for row in rows)
        print(f"| {age} | {attempts:,} | {sacks:,} | {100 * sacks / opportunities:.2f}%"
              f" | {opportunities / club_games:.3f} | {sacks / club_games:.3f} | {charted / club_games:.3f} |")

    pairs = [(seasons[seed, 1], seasons[seed, 6]) for seed in SEEDS]
    rate_changes = [100 * (season_rates(after)[0] - season_rates(before)[0]) for before, after in pairs]
    volumes, rates = zip(*(exposure_split(before, after) for before, after in pairs))
    counts = [season_rates(after)[2] - season_rates(before)[2] for before, after in pairs]
    print("\n| Season 6 minus season 1 | Paired effect [95% interval] |")
    print("| --- | ---: |")
    for label, changes in (("Sack rate (percentage points)", rate_changes), ("Sacks per club-game", counts),
                           ("Pass-opportunity volume contribution", volumes), ("Sacks per opportunity contribution", rates)):
        print(f"| {label} | {cell(paired_estimate(changes))} |")
    first_transition = [100 * (season_rates(seasons[seed, 2])[0] - season_rates(seasons[seed, 1])[0]) for seed in SEEDS]
    print(f"\nSack rate fell in {sum(delta < 0 for delta in rate_changes)} of {len(SEEDS)} careers.")
    print(f"Season 2 minus season 1 was {cell(paired_estimate(first_transition))} percentage points.")

    print("\n| Charted skill sample | Season 1 | Season 2 | Season 6 |")
    print("| --- | ---: | ---: | ---: |")
    for label, groups, skill in (("Passer awareness", ("passer",), "awareness"),
                                ("Passer speed", ("passer",), "speed"),
                                ("Offensive line technique", BLOCKERS, "technique"),
                                ("Tracked EDGE technique", ("rush EDGE",), "technique"),
                                ("Tracked DT technique", ("rush DT",), "technique")):
        values = [f"{skill_mean(by_age[age], groups, skill):.2f}" for age in (1, 2, 6)]
        print(f"| {label} | " + " | ".join(values) + " |")


if __name__ == "__main__":
    main()
