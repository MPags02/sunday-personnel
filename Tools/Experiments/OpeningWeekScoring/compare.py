"""Compare completed first-week releases using pinned endpoints and exact fixture pairing."""

import argparse
import json
from pathlib import Path
from random import Random
from statistics import fmean

COHORTS = {
    "Matched": (812471, 814355),
    "Held-out": (912471, 914355),
}
SHARDS = ("matched-first", "matched-second", "heldout-first", "heldout-second")
STAGES = (
    ("before", "26b041c2", "Published pre-redesign"),
    ("redesign", "b80c60f7", "Redesign before coaching"),
    ("adaptability", "67fb03e4", "Adaptability"),
    ("evaluation", "100bffe2", "Fourth-down and try Evaluation"),
    ("discipline", "7081521a", "Pre-snap discipline"),
    ("ball-security", "8803edb3", "Ball security"),
    ("after", "cc15086c", "Defender credit and published close"),
)


def read(root, stage):
    files = [root / f"{stage}-{shard}.json" for shard in SHARDS] if stage in ("before", "after") else [
        root / f"stage-{stage}.json"
    ]
    rows = [row for path in files for row in json.loads(path.read_text())]
    expected = [seed + 157 * index for cohort in COHORTS.values() for seed in cohort for index in range(12)]
    if [row["seed"] for row in rows] != expected:
        raise ValueError(f"Wrong calendar sequence in {stage}")
    weeks = {}
    for row in rows:
        grades = {club["clubID"]: club["openingOffenseGradeSum"] for club in row["clubs"]}
        games = {(game["fixture"], game["home"], game["away"]): (game["homePoints"], game["awayPoints"])
                 for game in row["schedule"] if game["week"] == 1}
        clubs = {club for _, home, away in games for club in (home, away)}
        if len(row["clubs"]) != 32 or set(grades) != clubs or len(games) != 16:
            raise ValueError(f"Incomplete Week 1 in {stage} seed {row['seed']}")
        if any(home == away or min(games[fixture, home, away]) < 0 for fixture, home, away in games):
            raise ValueError(f"Invalid first-week fixture in {stage} seed {row['seed']}")
        weeks[row["seed"]] = (row["user"], grades, games)
    return weeks


def estimate(deltas):
    rng = Random(123)
    draws = sorted(fmean(rng.choices(deltas, k=len(deltas))) for _ in range(6000))
    return f"{fmean(deltas):+.3f} [{draws[150]:+.3f}, {draws[5849]:+.3f}]"


def points(games):
    return sum(sum(score) for score in games.values()) / (2 * len(games))


def report(root):
    arms = {stage: read(root, stage) for stage, _, _ in STAGES}
    baseline = arms["before"]
    for stage, rows in arms.items():
        for seed, (club, grades, games) in rows.items():
            original_club, original_grades, original_games = baseline[seed]
            if (club, grades, games.keys()) != (original_club, original_grades, original_games.keys()):
                raise ValueError(f"Opening control differs in {stage} seed {seed}")
    print("# Week 1 scoring across the published release steps\n")
    print("Each revision has 48 identical calendar and GM selections, with 768 Week 1 fixtures "
          "and matching opening offensive grade totals. The endpoints are the verified regular-season "
          "replays. Intermediates advance the same careers by one week. Intervals resample calendar pairs. "
          "Differences include how each revision prepares its own games.\n")
    for label, roots in COHORTS.items():
        seeds = [seed + 157 * index for seed in roots for index in range(12)]
        observed = {stage: [points(arms[stage][seed][2]) for seed in seeds] for stage, _, _ in STAGES}
        print(f"## {label}\n")
        print("| Stage | Points per club-game | Change from previous stage [95% interval] |")
        print("| --- | ---: | ---: |")
        previous = None
        for stage, revision, title in STAGES:
            current = observed[stage]
            change = "—" if previous is None else estimate([b - a for a, b in zip(previous, current, strict=True)])
            print(f"| {title} ({revision}) | {fmean(current):.3f} | {change} |")
            previous = current
        combined = [b - a for a, b in zip(observed["before"], observed["after"], strict=True)]
        print(f"\nPublished Week 1 change was {estimate(combined)} points per club-game.\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", type=Path)
    report(parser.parse_args().inputs)
