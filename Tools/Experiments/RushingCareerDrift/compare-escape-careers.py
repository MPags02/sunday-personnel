"""Summarize the matched six-season running-back escape experiment."""

import argparse
import json
import math
import random
from pathlib import Path
from statistics import fmean, quantiles

SEEDS = (381021, 381047, 381073, 381091, 381107, 381131, 381163, 381191)
COHORTS = {"first-four": SEEDS[:4], "second-four": SEEDS[4:]}
AGES = range(1, 7)


def load(root, arm):
    records = {}
    for cohort, seeds in COHORTS.items():
        path = root / f"career-trends-{arm}-{cohort}" / f"{cohort}.jsonl"
        rows = [json.loads(line) for line in path.read_text().splitlines()]
        if [(row["seed"], row["season"]) for row in rows] != [
            (seed, age) for seed in seeds for age in AGES
        ]:
            raise ValueError(f"Incomplete or unordered career seasons in {path}")
        for row in rows:
            season = row["report"]
            backs = season["backfield"]
            if not (
                season["games"] == 272 and backs["clubGames"] == 544
                and 0 < backs["escapes"] < backs["charted"] <= backs["carries"]
                and 0 <= backs["longRuns"] <= backs["carries"]
                and 0 <= backs["fumbles"] <= backs["carries"]
                and 0 < backs["carries"] <= season["rushing"]["All designed runs"]["runs"]
            ):
                raise ValueError(f"Invalid game or carry accounting in {path} at {row['seed']}, {row['season']}")
            corrected = math.sqrt(max(0, backs["uncorrectedSpread"] ** 2 - backs["samplingVariance"]))
            if not math.isclose(backs["rawSpread"], corrected, rel_tol=1e-10, abs_tol=1e-10):
                raise ValueError(f"Club spread did not reconcile in {path} at {row['seed']}, {row['season']}")
            records[row["seed"], row["season"]] = season
    return records


def metrics(season):
    row = season["backfield"]
    all_runs = season["rushing"]["All designed runs"]
    carry_skills = season["actualSkills"]["carrier RB"]
    held = row["heldYardsAfterContact"]
    escaped = row["escapedYardsAfterContact"]
    unmarked_or_before_contact = row["yards"] - held - escaped
    return {
        "Club rushing spread": row["rawSpread"],
        "Bottom-quartile YPC": row["bottomQuartileYPC"],
        "Running-back YPC": row["yards"] / row["carries"],
        "YPC before or without charted contact": unmarked_or_before_contact / row["carries"],
        "YPC from held charted contact": held / row["carries"],
        "YPC from escaped charted contact": escaped / row["carries"],
        "Rated power of RB carriers on designed runs": carry_skills["power"] / carry_skills["count"],
        "Rated speed of RB carriers on designed runs": carry_skills["speed"] / carry_skills["count"],
        "Designed-run YPC": all_runs["yards"] / all_runs["runs"],
        "Carries per club-game": row["carries"] / row["clubGames"],
        "Points per club-game": row["pointsPerClubGame"],
        "Fumbles per 100 carries": 100 * row["fumbles"] / row["carries"],
        "20+ gains per 100 carries": 100 * row["longRuns"] / row["carries"],
        "Escapes per 100 charted carries": 100 * row["escapes"] / row["charted"],
        "Held YAC": row["heldYardsAfterContact"] / (row["charted"] - row["escapes"]),
        "Escaped YAC": row["escapedYardsAfterContact"] / row["escapes"],
    }


def paired_estimate(pairs):
    randomizer = random.Random(314381)
    estimates = [fmean(randomizer.choices(pairs, k=len(pairs))) for _ in range(10000)]
    percentiles = quantiles(estimates, n=40, method="inclusive")
    lower, upper = percentiles[0], percentiles[-1]
    return {"mean": fmean(pairs), "interval": [lower, upper],
            "positive": sum(value > 0 for value in pairs), "negative": sum(value < 0 for value in pairs)}


def report(control, trial):
    for seed in SEEDS:
        if control[seed, 1]["opening"] != trial[seed, 1]["opening"]:
            raise ValueError(f"Opening roster skill totals differ for seed {seed}")
    before = {key: metrics(row) for key, row in control.items()}
    after = {key: metrics(row) for key, row in trial.items()}
    changes = {age: {} for age in AGES}
    drift = {}
    for metric in next(iter(before.values())):
        for age in AGES:
            original = [before[seed, age][metric] for seed in SEEDS]
            modified = [after[seed, age][metric] for seed in SEEDS]
            changes[age][metric] = {
                "control": fmean(original), "trial": fmean(modified),
                **paired_estimate([new - old for old, new in zip(original, modified)]),
            }
        old = [before[seed, 6][metric] - before[seed, 1][metric] for seed in SEEDS]
        new = [after[seed, 6][metric] - after[seed, 1][metric] for seed in SEEDS]
        drift[metric] = {"control": fmean(old), "trial": fmean(new),
                         **paired_estimate([trial_change - old_change for old_change, trial_change in zip(old, new)])}
    return {
        "seasonEffects": changes, "pairedChangeInSixSeasonTrend": drift,
        "careerSeeds": SEEDS,
        "gameCountPerEngine": sum(row["games"] for row in control.values()),
        "pairedSeasonMeasurements": [
            {"seed": seed, "age": age,
             "control": control[seed, age]["backfield"], "trial": trial[seed, age]["backfield"],
             "controlDesignedRunYPC": before[seed, age]["Designed-run YPC"],
             "trialDesignedRunYPC": after[seed, age]["Designed-run YPC"]}
            for seed in SEEDS for age in AGES
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--trial-arm", choices=("escape-trial", "first-wrap"), default="escape-trial")
    args = parser.parse_args()
    result = report(load(args.artifacts, "released-474"), load(args.artifacts, args.trial_arm))
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
