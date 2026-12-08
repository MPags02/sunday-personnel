"""Reconcile active RB speed changes before and after the queued aging change."""
import argparse
from pathlib import Path
from runpy import run_path
from statistics import fmean


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("released", type=Path)
    parser.add_argument("age_only", type=Path)
    args = parser.parse_args()
    folder = Path(__file__).parent
    original = run_path(str(folder / "compare-age-only-camp.py"))
    stages = original["stages"]
    skills = run_path(str(folder / "released-personnel-skill-drift.py"))
    seeds = original["SEEDS"]

    def measure(root):
        records = original["career"]["load"](root, "released-420")
        trace = stages["load"](root)
        result = {}
        for seed in seeds:
            pieces = [stages["estimate"](trace, ("RB",), "speed", index, seeds=(seed,))
                      for index in range(len(stages["STAGES"]))]
            within = skills["roster_split"](records, seed, ("RB",), "speed")
            offseason = [sum(checkpoint[i] for checkpoint in pieces) for i in range(3)]
            during = within[1] + within[2]
            skills["require_equal"](during + offseason[0], within[0], f"Opening-day speed for {seed}")
            result[seed] = [
                (within[0],), (during, within[1], within[2]), tuple(offseason), *pieces,
            ]
        return result

    released = measure(args.released)
    age_only = measure(args.age_only)
    labels = ("Opening day, season 1 to 6", "In season, summed", "Offseason, summed", *stages["STAGES"])
    print("| RB roster speed | Component | Released | Age only | Difference [95% interval] |")
    print("| --- | --- | ---: | ---: | ---: |")
    for index, label in enumerate(labels):
        for field, component in enumerate(("Total", "Returning players", "Roster movement")):
            if field and label.startswith("Opening day,"):
                continue
            before = [released[seed][index][field] for seed in seeds]
            after = [age_only[seed][index][field] for seed in seeds]
            change = original["confidence"]([new - old for old, new in zip(before, after)])
            print(f"| {label} | {component} | {fmean(before):+.3f} | {fmean(after):+.3f} | {change} |")


if __name__ == "__main__":
    main()
