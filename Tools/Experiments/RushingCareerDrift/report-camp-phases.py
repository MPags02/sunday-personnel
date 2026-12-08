"""Verify and compare the subdivisions of the draft and camp checkpoint."""
import argparse
import json
from pathlib import Path
from runpy import run_path

HERE = Path(__file__).resolve().parent
comparison = run_path(str(HERE / "compare-age-only-camp.py"))
stages = comparison["stages"]
expected = ("Draft before training", "Training camp ratings", "Seller and trade desks", "Medical recovery and holdouts")
camp_stage = stages["STAGES"].index("Draft and camp opening")


def load(results, reference, arm, prefix):
    root = results / arm
    verified = stages["load"](root)
    records = {}
    for cohort, seeds in stages["COHORTS"].items():
        report = root / f"career-trends-released-420-{cohort}"
        prior = reference / f"{prefix}-{cohort}"
        for filename in (f"{cohort}.jsonl", "stages.jsonl"):
            if (report / filename).read_bytes() != (prior / filename).read_bytes():
                raise ValueError(f"{arm}/{cohort}/{filename} differs from the prior exact run")
        rows = [json.loads(line) for line in (report / "camp.jsonl").read_text().splitlines()]
        required = [(seed, age) for seed in seeds for age in range(1, 6)]
        if [(row["seed"], row["season"]) for row in rows] != required:
            raise ValueError(f"{arm}/{cohort} is missing camp boundaries")
        for key, row in zip(required, rows):
            parts = row["steps"]
            whole = verified[key][camp_stage]
            if tuple(part["name"] for part in parts) != expected:
                raise ValueError(f"Unexpected draft and camp split for {arm}/{key}")
            if parts[0]["before"] != whole["before"] or parts[-1]["after"] != whole["after"]:
                raise ValueError(f"Split endpoints differ at {arm}/{key}")
            if any(left["after"] != right["before"] for left, right in zip(parts, parts[1:])):
                raise ValueError(f"Split breaks the roster chain at {arm}/{key}")
            if parts[1]["arrivals"] or parts[1]["departures"]:
                raise ValueError(f"Training moved players between rosters in {arm}/{key}")
            for part in parts:
                stages["validate_movement"](part)
            records[key] = parts

    for seed in stages["SEEDS"]:
        parts = [stages["estimate"](records, ("RB",), "speed", i, seeds=(seed,))[0]
                 for i in range(len(expected))]
        total = stages["estimate"](verified, ("RB",), "speed", camp_stage, seeds=(seed,))[0]
        stages["check"](sum(parts), total, f"{arm} RB speed split for {seed}")
    return records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path)
    parser.add_argument("released_reference", type=Path)
    parser.add_argument("treated_reference", type=Path)
    args = parser.parse_args()
    control = load(args.results, args.released_reference, "control", "roster-stages")
    treated = load(args.results, args.treated_reference, "age-only", "treated-stages")

    print("# Running-back speed from the draft through camp opening")
    print()
    print("All eight calendars and both original sets of season and checkpoint ledgers reproduced exactly.")
    print("The table adds changes over five offseasons per career and then averages the eight careers.")
    print()
    print("| Step | Component | Released | Age-only | Paired change [95% interval] |")
    print("| --- | --- | ---: | ---: | ---: |")
    for index, step in enumerate(expected):
        for column, component in enumerate(("Total", "Returning players", "Roster movement")):
            before = stages["estimate"](control, ("RB",), "speed", index)[column]
            after = stages["estimate"](treated, ("RB",), "speed", index)[column]
            changes = [stages["estimate"](treated, ("RB",), "speed", index, seeds=(seed,))[column]
                       - stages["estimate"](control, ("RB",), "speed", index, seeds=(seed,))[column]
                       for seed in stages["SEEDS"]]
            print(f"| {step} | {component} | {before:+.3f} | {after:+.3f} | {comparison['confidence'](changes)} |")


if __name__ == "__main__":
    main()
