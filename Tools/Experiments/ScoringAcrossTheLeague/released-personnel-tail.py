"""Reconcile scoring changes in the paired released personnel calendars."""
import argparse
from collections import defaultdict
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean

HERE = Path(__file__).resolve().parent
paired = run_path(str(HERE / "trade-batch-scoring.py"))
GAMES = 17
CUTOFF = 200
SCORES = (
    ("Passing TD", "passTD", "attempts", 6),
    ("Rushing TD", "rushTD", "carries", 6),
    ("Field goals", "fg", "fgAttempts", 3),
)


def scoring(club):
    points = [club[key] * value for _, key, _, value in SCORES] + [club["pat"]]
    return (*points, club["points"] - sum(points), club["points"])


def mean_components(clubs):
    changes = [[new - old for old, new in zip(scoring(before), scoring(after))]
               for before, after in clubs]
    values = [fmean(column) / GAMES for column in zip(*changes)]
    if not isclose(sum(values[:-1]), values[-1], abs_tol=1e-10):
        raise ValueError("Scoring components failed to reconcile")
    return values


def verify_pairs(directory):
    groups = {}
    for cohort, file_label, key in (("Matched", "matched", "matched"), ("Held-out", "heldout", "heldOut")):
        before, after = (paired["read_cohort"](directory, arm, file_label) for arm in paired["ARMS"])
        start = paired["FIRST_SEEDS"][key]
        seeds = [start + calendar * 157 for calendar in range(24)]
        if any([season["seed"] for season in arm] != seeds for arm in (before, after)):
            raise ValueError(f"Calendar pair incomplete or out of order for {cohort}")
        seasons = []
        for original, updated in zip(before, after):
            before_scores, after_scores = (paired["fixture_scores"](row) for row in (original, updated))
            if before_scores.keys() != after_scores.keys() or original["user"] != updated["user"]:
                raise ValueError("Fixture identities or GM's club changed")
            ranked = sorted(original["clubs"], key=lambda club: (club["openingOffenseGradeSum"], club["clubID"]))
            new_clubs = {club["clubID"]: club for club in updated["clubs"]}
            clubs = [(club, new_clubs[club["clubID"]]) for club in ranked]
            if any(p[key] != q[key] for p, q in clubs for key in ("club", "openingOffenseGradeSum")):
                raise ValueError("The opening club or grade changed")
            seasons.append([clubs[index:index + 8] for index in range(0, 32, 8)])
        groups[cohort] = seasons
    return groups


def scoring_rate(pairs, stat, opportunities, points):
    periods = list(zip(*pairs))
    chances = [sum(club[opportunities] for club in period) for period in periods]
    made = [sum(club[stat] for club in period) for period in periods]
    if min(chances) <= 0 or any(not 0 <= result <= count for result, count in zip(made, chances)):
        raise ValueError(f"Invalid opportunity accounting for {stat}")
    old, new = (result / count for result, count in zip(made, chances))
    club_games = len(pairs) * GAMES
    volume = (chances[1] - chances[0]) * fmean((old, new)) * points / club_games
    conversion = (new - old) * fmean(chances) * points / club_games
    total = (made[1] - made[0]) * points / club_games
    if not isclose(volume + conversion, total, abs_tol=1e-10):
        raise ValueError(f"Opportunity volume and conversion do not reconcile for {stat}")
    return volume, conversion, total


def signed(values):
    return " | ".join(f"{value:+.3f}" for value in values)


def render(groups):
    print("| Cohort | Opening offense quartile | Passing TD | Rushing TD | Field goals | Extra points | Other scoring | Total [95% interval] |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    transitions = defaultdict(list)
    for cohort, seasons in groups.items():
        for quartile in range(4):
            chunks = [season[quartile] for season in seasons]
            readings = [mean_components(clubs) for clubs in chunks]
            data = [fmean(metric) for metric in zip(*readings)]
            low, high = paired["paired_interval"]([point_change[-1] for point_change in readings])["interval95"]
            print(f"| {cohort} | {quartile + 1} | {signed(data)} [{low:+.3f}, {high:+.3f}] |")
            for pairs in chunks:
                for before, after in pairs:
                    crossed = (before["points"] < CUTOFF, after["points"] < CUTOFF)
                    transitions[crossed].append((before, after))

    print()
    print("| Lowest opening quartile | Opportunity volume | Production per opportunity | Total |")
    print("| --- | ---: | ---: | ---: |")
    bottom = [club for seasons in groups.values() for season in seasons for club in season[0]]
    for label, stat, opportunities, points in SCORES:
        print(f"| {label} | {signed(scoring_rate(bottom, stat, opportunities, points))} |")

    print()
    print("| Club seasons crossing 200 points | Clubs | Passing TD | Rushing TD | Field goals | Extra points | Other scoring | Total |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for label, status in (("Moved below 200", (False, True)), ("Reached or cleared 200", (True, False))):
        matches = transitions[status]
        if matches:
            print(f"| {label} | {len(matches)} | {signed(mean_components(matches))} |")
    before = sum(len(rows) for (old, _), rows in transitions.items() if old)
    after = sum(len(rows) for (_, new), rows in transitions.items() if new)
    print()
    print(f"Club seasons under 200: {before} → {after}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path)
    args = parser.parse_args()
    render(verify_pairs(args.artifacts))


if __name__ == "__main__":
    main()
