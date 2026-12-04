"""Summarize the paired opening-roster replay using the NFL study's carry groups."""

import argparse
from collections import Counter, defaultdict
import csv
from itertools import groupby
import json
from pathlib import Path
from statistics import fmean

from nfl import Carry, build_season, situation


ARMS = {"opening", "halfPower", "halfPowerSpeedAwareness"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("carries", type=Path)
    parser.add_argument("scores", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    results = defaultdict(dict)
    fixtures = {}
    scores = {}
    with args.scores.open(newline="") as stream:
        for seed, arm, games, points in csv.reader(stream):
            scores[int(seed), arm] = int(games), int(points)
    with args.carries.open(newline="") as stream:
        for (seed, arm), rows in groupby(csv.DictReader(stream), lambda row: (int(row["seed"]), row["arm"])):
            counts = Counter()
            carries, contact_yards, after_contact = [], [], []
            for row in rows:
                yards = int(row["yards"])
                carries.append(Carry(row["club"], row["game"], row["player"], "",
                                     yards, situation(int(row["down"]), int(row["toGo"]), int(row["goal"]))))
                counts["backCarries"] += 1
                counts["fumbles"] += int(row["fumble"])
                counts["gains20Plus"] += yards >= 20
                counts["losses"] += yards < 0
                if row["firstContact"]:
                    contact = int(row["firstContact"])
                    contact_yards.append(contact)
                    after_contact.append(yards - contact)
            summary, clubs, *_ = build_season(carries, counts)
            games, points = scores[seed, arm]
            club_games = {(carry.team, carry.game) for carry in carries}
            if len(clubs) != 32 or games != 272 or len(club_games) != 544:
                raise ValueError(f"{seed} {arm}: expected all 544 club-games")
            if club_games != fixtures.setdefault(seed, club_games) or arm in results[seed]:
                raise ValueError(f"{seed} {arm}: fixture mismatch or duplicate arm")
            summary.update({
                "clubGames": len(club_games), "pointsPerClubGame": points / len(club_games),
                "chartedContact": len(contact_yards), "yardsAtChartedFirstContact": fmean(contact_yards),
                "yardsAfterChartedFirstContact": fmean(after_contact),
            })
            results[seed][arm] = summary
    if len(results) == 0 or any(set(arms) != ARMS for arms in results.values()):
        raise ValueError("Each seed must include all three arms")
    report = {"engineRevision": args.revision, "seeds": results}
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
