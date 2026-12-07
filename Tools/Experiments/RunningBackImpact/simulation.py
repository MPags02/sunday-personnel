"""Summarize the paired opening-roster replay using the NFL study's carry groups."""

import argparse
from collections import Counter, defaultdict
import csv
from hashlib import sha256
from itertools import groupby
import json
from pathlib import Path
from statistics import covariance, fmean

from nfl import Carry, build_season, situation


ARMS = {
    "opening", "halfPower", "halfSpeed", "halfAwareness",
    "halfPowerSpeed", "halfPowerAwareness", "halfSpeedAwareness", "halfPowerSpeedAwareness",
}
STAGES = ("beforeChartedContact", "afterChartedContact", "withoutChartedContact")


def contact_contribution(games):
    clubs = defaultdict(list)
    for (club, _), game in games.items():
        clubs[club].append(game)
    averages, noise = [], []
    for boxes in clubs.values():
        attempts = sum(box[3] for box in boxes)
        mean = [sum(box[i] for box in boxes) / attempts for i in range(3)]
        residuals = [[box[i] - mean[i] * box[3] for i in range(3)] for box in boxes]
        scale = len(boxes) / ((len(boxes) - 1) * attempts ** 2)
        averages.append(mean)
        noise.append([scale * sum(row[i] * sum(row) for row in residuals) for i in range(3)])

    # Every carry adds to exactly one or two stages. Covariance with the total
    # apportions the club variance and the sampling correction across the stages.
    total = [sum(row) for row in averages]
    return {stage: covariance([row[i] for row in averages], total) - fmean(row[i] for row in noise)
            for i, stage in enumerate(STAGES)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("carries", type=Path)
    parser.add_argument("scores", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--opening-only", action="store_true")
    args = parser.parse_args()
    expected_arms = {"opening"} if args.opening_only else ARMS
    results = defaultdict(dict)
    fixtures = {}
    scores = {}
    with args.scores.open(newline="") as stream:
        for seed, arm, games, points in csv.reader(stream):
            key = int(seed), arm
            if key in scores:
                raise ValueError(f"Duplicate score arm: {key}")
            scores[key] = int(games), int(points)
    with args.carries.open(newline="") as stream:
        for (seed, arm), rows in groupby(csv.DictReader(stream), lambda row: (int(row["seed"]), row["arm"])):
            counts = Counter()
            carries, contact_yards, after_contact = [], [], []
            game_stages = defaultdict(lambda: [0, 0, 0, 0])
            paths = defaultdict(lambda: [0, 0])
            contact_paths = defaultdict(lambda: [0, 0])
            for row in rows:
                yards = int(row["yards"])
                carries.append(Carry(row["club"], row["game"], row["player"], "",
                                     yards, situation(int(row["down"]), int(row["toGo"]), int(row["goal"]))))
                counts["backCarries"] += 1
                counts["fumbles"] += int(row["fumble"])
                counts["gains20Plus"] += yards >= 20
                counts["losses"] += yards < 0
                if "contactKind" in row:
                    first = row["firstContact"]
                    kind = row["contactKind"]
                    if bool(first) != kind.startswith("charted") or kind not in {
                        "chartedHeld", "chartedEscaped", "unmarkedHeld", "unmarkedEscaped", "noContact"
                    }:
                        raise ValueError(f"Inconsistent first contact: {row}")
                    path = paths[row["lane"], kind]
                    path[0] += 1
                    path[1] += yards
                    if first:
                        beyond = contact_paths[kind]
                        beyond[0] += 1
                        beyond[1] += yards - int(first)
                stages = game_stages[row["club"], row["game"]]
                stages[3] += 1
                if row["firstContact"]:
                    contact = int(row["firstContact"])
                    contact_yards.append(contact)
                    after_contact.append(yards - contact)
                    stages[0] += contact
                    stages[1] += yards - contact
                else:
                    stages[2] += yards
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
                "clubVarianceByContactStage": contact_contribution(game_stages),
            })
            if paths:
                summary["laneContactPaths"] = [
                    {"lane": lane, "contact": contact, "carries": attempts, "yards": yards}
                    for (lane, contact), (attempts, yards) in sorted(paths.items())
                ]
                summary["chartYardsAfterContact"] = {
                    kind: {"carries": attempts, "yards": yards}
                    for kind, (attempts, yards) in sorted(contact_paths.items())
                }
                summary["lowestQuartileClubYPC"] = fmean(sorted(line.ypc for line in clubs.values())[:8])
                summary["clubsAtOrBelowThreeYPC"] = sum(line.ypc <= 3 for line in clubs.values())
            results[seed][arm] = summary
    if not results or any(set(arms) != expected_arms for arms in results.values()):
        raise ValueError(f"Each seed must include these arms: {sorted(expected_arms)}")
    if set(scores) != {(seed, arm) for seed in results for arm in expected_arms}:
        raise ValueError("Score arms do not match the observed carry arms")
    report = {"engineRevision": args.revision, "seeds": results}
    if args.opening_only:
        report["fixtureDigests"] = {
            seed: sha256(json.dumps(sorted(games), separators=(",", ":")).encode()).hexdigest()
            for seed, games in fixtures.items()
        }
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
