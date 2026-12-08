"""Compare the four same-seed career replays before and after the released personnel calls."""
import argparse
import math
from pathlib import Path
from runpy import run_path
from statistics import fmean, median

shared = run_path(str(Path(__file__).with_name("compare-releases.py")))
thresholds = {"passingYards": 5477, "receptions": 149, "receivingYards": 1964, "fieldGoals": 44}
categories = tuple(thresholds)


def load(root, prefix):
    seasons = shared["load"](root, prefix)
    for pair, row in seasons.items():
        leaders = {category: shared["leader"](row, category)[key] for category, key in shared["LEADERS"].items()}
        leaders["fieldGoals"] = row["kickingLeader"]["makes"]
        for category, threshold in thresholds.items():
            hits = row["recordsExceeded"][category]
            if hits < 0 or (hits > 0) != (leaders[category] > threshold):
                raise ValueError(f"Record threshold disagrees with the {category} leader at {pair}")
    return seasons


def kick_contributions(before, after):
    pairs = []
    for key in before:
        old, new = [arm[key]["kickingLeader"] for arm in (before, after)]
        old_attempts, new_attempts = old["attempts"], new["attempts"]
        for leader in (old, new):
            if not 0 <= leader["makes"] <= leader["attempts"] or not leader["attempts"]:
                raise ValueError(f"Invalid leading kicker volume for {key}")
        old_rate, new_rate = old["makes"] / old_attempts, new["makes"] / new_attempts
        change = new["makes"] - old["makes"]
        opportunities = (new_attempts - old_attempts) * (old_rate + new_rate) / 2
        conversion = (new_rate - old_rate) * (old_attempts + new_attempts) / 2
        if not math.isclose(opportunities + conversion, change, rel_tol=0, abs_tol=1e-9):
            raise ValueError(f"Leading kicker contributions differ for {key}")
        pairs.append((change, opportunities, conversion))
    return tuple(fmean(column) for column in zip(*pairs))


def report(before, after):
    print("# Single-season records after the released personnel calls\n")
    print("Four matched 16-season careers cover 17,408 regular-season games on each engine.")
    print("Each comparison pairs the same calendar seed and career age. The leading player can change between versions.")
    print("A crossing counts one category in one season when at least one player exceeds the issue's threshold.\n")
    print("| Calendar | Engine | Passing yards | Receptions | Receiving yards | Field goals | All crossings |")
    print("| --- | --- | ---: | ---: | ---: | ---: | ---: |")
    for seed in (*shared["SEEDS"], "All"):
        for label, arm in (("Before #420", before), ("Current main", after)):
            subset = {key: row for key, row in arm.items() if seed == "All" or key[0] == seed}
            counts = shared["describe"](subset)["seasonsAboveRecord"]
            print(f"| {seed} | {label} | " + " | ".join(str(counts[category]) for category in categories)
                  + f" | {sum(counts.values())} |")

    print("\n| League or leader measure | Before #420 | Current main |")
    print("| --- | ---: | ---: |")
    for title, metric in (("Pass attempts per club-game", "leaguePassAttemptsPerClubGame"),
                          ("Receiving targets per club-game", "leagueReceivingTargetsPerClubGame")):
        values = [shared["describe"](arm)[metric] for arm in (before, after)]
        print(f"| {title} | {values[0]:.3f} | {values[1]:.3f} |")
    for title, key in (("Field-goal attempts per club-game", "attempts"), ("Made field goals per club-game", "makes")):
        values = [sum(row["kicking"][key] for row in arm.values()) / (2 * sum(row["games"] for row in arm.values()))
                  for arm in (before, after)]
        print(f"| {title} | {values[0]:.3f} | {values[1]:.3f} |")
    for title, key in (("Median leading kicker attempts", "attempts"), ("Median leading kicker makes", "makes")):
        values = [median(row["kickingLeader"][key] for row in arm.values()) for arm in (before, after)]
        print(f"| {title} | {values[0]:.1f} | {values[1]:.1f} |")

    print("\n| Season leader category | Mean paired change | From opportunity count | From production per opportunity |")
    print("| --- | ---: | ---: | ---: |")
    changes = shared["paired"](before, after)
    for category in categories[:-1]:
        print(f"| {category} | " + " | ".join(f"{change:+.2f}" for change in changes[category].values()) + " |")
    print("| fieldGoals | " + " | ".join(f"{change:+.2f}" for change in kick_contributions(before, after)) + " |")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("current", type=Path)
    args = parser.parse_args()
    report(load(args.reference, "run-response"), load(args.current, "current"))
