"""Compare four same-seed career replays across two published revisions."""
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


def report(before, after, *, before_label, after_label, change, age_breakdown=False):
    print(f"# Single-season records after the {change}\n")
    print("Four matched 16-season careers cover 17,408 regular-season games on each engine.")
    print(f"The revisions span the {change} and other intervening changes. The comparison measures their combined effect.")
    print("Each comparison pairs the same calendar seed and career age. The leading player can change between versions.")
    print("A crossing counts one category in one season when at least one player exceeds the issue's threshold.\n")
    print("| Calendar | Engine | Passing yards | Receptions | Receiving yards | Field goals | All crossings |")
    print("| --- | --- | ---: | ---: | ---: | ---: | ---: |")
    for seed in (*shared["SEEDS"], "All"):
        for label, arm in ((before_label, before), (after_label, after)):
            subset = {key: row for key, row in arm.items() if seed == "All" or key[0] == seed}
            counts = shared["describe"](subset)["seasonsAboveRecord"]
            print(f"| {seed} | {label} | " + " | ".join(str(counts[category]) for category in categories)
                  + f" | {sum(counts.values())} |")

    if age_breakdown:
        report_age_breakdown(before, after, before_label, after_label)
    print(f"\n| League or leader measure | {before_label} | {after_label} |")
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

    print(f"\n| Kick distance | Attempts per club-game ({before_label}) | Attempts per club-game ({after_label})"
          f" | Make rate ({before_label}) | Make rate ({after_label}) |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for band, title in (("under40", "Under 40"), ("40-49", "40–49"), ("50-59", "50–59"), ("60plus", "60 or longer")):
        volumes, rates = [], []
        for arm in (before, after):
            rows = [row["kicking"]["distances"].get(band, {"attempts": 0, "makes": 0}) for row in arm.values()]
            attempts = sum(row["attempts"] for row in rows)
            makes = sum(row["makes"] for row in rows)
            if not 0 <= makes <= attempts:
                raise ValueError(f"Invalid kicking totals for {band}")
            club_games = 2 * sum(row["games"] for row in arm.values())
            volumes.append(f"{attempts / club_games:.3f}")
            rates.append(f"{makes / attempts:.1%}" if attempts else "—")
        print(f"| {title} | " + " | ".join(volumes + rates) + " |")

    print("\n| Season leader category | Mean paired change | From opportunity count | From production per opportunity |")
    print("| --- | ---: | ---: | ---: |")
    changes = shared["paired"](before, after)
    for category in categories[:-1]:
        print(f"| {category} | " + " | ".join(f"{change:+.2f}" for change in changes[category].values()) + " |")
    print("| fieldGoals | " + " | ".join(f"{change:+.2f}" for change in kick_contributions(before, after)) + " |")



def report_age_breakdown(before, after, before_label, after_label):
    print("\n| Career season | Engine | Seasons sampled | Passing yards | Receptions | Receiving yards | Field goals |")
    print("| --- | --- | ---: | ---: | ---: | ---: | ---: |")
    for first, last in ((1, 1), (2, 4), (5, 8), (9, 12), (13, 16)):
        age = str(first) if first == last else f"{first}–{last}"
        for label, arm in ((before_label, before), (after_label, after)):
            subset = {key: row for key, row in arm.items() if first <= key[1] + 1 <= last}
            counts = shared["describe"](subset)["seasonsAboveRecord"]
            print(f"| {age} | {label} | {len(subset)} | "
                  + " | ".join(str(counts[category]) for category in categories) + " |")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("current", type=Path)
    parser.add_argument("--before", default="26b041c2")
    parser.add_argument("--after", default="cc15086c")
    parser.add_argument("--change", default="head-coach release")
    parser.add_argument("--age-breakdown", action="store_true")
    args = parser.parse_args()
    report(load(args.reference, "current"), load(args.current, "current"),
           before_label=args.before, after_label=args.after, change=args.change, age_breakdown=args.age_breakdown)
