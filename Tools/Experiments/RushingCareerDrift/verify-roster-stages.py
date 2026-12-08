"""Validate roster stage ledgers and reconcile who changed between checkpoints."""
import argparse
import json
from pathlib import Path
from runpy import run_path
from statistics import fmean

HERE = Path(__file__).resolve().parent
previous = run_path(str(HERE / "released-personnel-skill-drift.py"))
check = previous["require_equal"]
change_units = previous["change_units"]
combine = previous["combine"]
SEEDS = previous["SEEDS"]
COHORTS = previous["prior"]["prior"]["COHORTS"]
ROLES = ("QB", "RB", "OT", "OG", "C", "EDGE", "DT", "LB")
TRAITS = ("power", "speed", "technique", "awareness", "stamina")
STAGES = (
    "Season review preparation", "Reserve players returned", "Restore opening-season ratings",
    "Annual retention review", "Open free agency", "First market round", "Draft and camp opening",
    "GM cutdown", "Other camp work and Opening Day",
)
MEASURES = (
    ("RB speed", ("RB",), "speed"), ("RB power", ("RB",), "power"),
    ("OL power", ("OT", "OG", "C"), "power"), ("LB awareness", ("LB",), "awareness"),
)


def validate_movement(step):
    for role in ROLES:
        before = step["before"].get(role, {})
        after = step["after"].get(role, {})
        common = step["growth"].get(role, {})
        arrivals = step["arrivals"].get(role, {})
        departures = step["departures"].get(role, {})
        count = common.get("count", 0)
        if count + departures.get("count", 0) != before.get("count", 0):
            raise ValueError(f"Before count does not reconcile for {role} at {step['name']}")
        if count + arrivals.get("count", 0) != after.get("count", 0):
            raise ValueError(f"After count does not reconcile for {role} at {step['name']}")
        for trait in TRAITS:
            expected = before.get(trait, 0) + common.get(trait, 0) + arrivals.get(trait, 0) - departures.get(trait, 0)
            check(after.get(trait, 0), expected, f"{step['name']} {role} {trait}")


def compare_endpoint(snapshot, expected):
    for role in ROLES:
        for field in ("count", *TRAITS):
            check(snapshot.get(role, {}).get(field, 0), expected.get(role, {}).get(field, 0), f"Archive endpoint {role} {field}")


def load(directory):
    records = {}
    for cohort, seeds in COHORTS.items():
        members = directory / f"career-trends-released-420-{cohort}"
        stages = [json.loads(line) for line in (members / "stages.jsonl").read_text().splitlines()]
        reference = {(row["seed"], row["season"]): row["report"]
                     for row in map(json.loads, (members / f"{cohort}.jsonl").read_text().splitlines())}
        if [(row["seed"], row["season"]) for row in stages] != [(seed, age) for seed in seeds for age in range(1, 6)]:
            raise ValueError(f"Invalid or incomplete checkpoints for {cohort}")
        for row in stages:
            seed, season, steps = row["seed"], row["season"], row["steps"]
            if tuple(step["name"] for step in steps) != STAGES:
                raise ValueError(f"Out-of-order checkpoints for {seed}, {season}")
            compare_endpoint(steps[0]["before"], reference[seed, season]["end"])
            compare_endpoint(steps[-1]["after"], reference[seed, season + 1]["opening"])
            for first, second in zip(steps, steps[1:]):
                if first["after"] != second["before"]:
                    raise ValueError(f"Broken checkpoint chain for {seed}, {season}")
            for step in steps:
                validate_movement(step)
            records[seed, season] = steps
    return records


def estimate(records, groups, trait, step_index, seeds=SEEDS):
    totals = []
    for seed in seeds:
        same_players = turnover = 0.0
        for age in range(1, 6):
            step = records[seed, age][step_index]
            old = combine(step["before"], groups, trait)
            new = combine(step["after"], groups, trait)
            _, growth = combine(step["growth"], groups, trait)
            arrived, incoming = combine(step["arrivals"], groups, trait)
            departed, outgoing = combine(step["departures"], groups, trait)
            same_players += change_units(old, new, growth)
            turnover += change_units(old, new, incoming - outgoing, arrived - departed)
        totals.append((same_players, turnover))
    common, mix = map(fmean, zip(*totals))
    return common + mix, common, mix


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path)
    args = parser.parse_args()
    records = load(args.artifacts)
    print("| Skill | Checkpoint | Change | Same players | Roster movement |")
    print("| --- | --- | ---: | ---: | ---: |")
    for label, groups, trait in MEASURES:
        for index, stage in enumerate(STAGES):
            values = estimate(records, groups, trait, index)
            print(f"| {label} | {stage} | " + " | ".join(f"{value:+.3f}" for value in values) + " |")


if __name__ == "__main__":
    main()
