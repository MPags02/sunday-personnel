"""Compare the exact released and age-only offseason ledgers."""
import argparse
from pathlib import Path
from runpy import run_path
from statistics import fmean

HERE = Path(__file__).resolve().parent
stages = run_path(str(HERE / "verify-roster-stages.py"))
career = run_path(str(HERE / "compare-escape-careers.py"))
SEEDS = career["SEEDS"]
RETENTION = stages["STAGES"].index("Annual retention review")
CAMP = stages["STAGES"].index("Draft and camp opening")
METRICS = (
    "Rated speed of RB carriers on designed runs", "Running-back YPC",
    "Designed-run YPC", "Bottom-quartile YPC", "20+ gains per 100 carries",
)
BEFORE_FIRST_CAMP = ("opening", "end", "rushing", "actualSkills", "backfield", "passAttempts", "sacksTaken")


def confidence(values):
    result = career["paired_estimate"](values)
    low, high = result["interval"]
    return f"{result['mean']:+.3f} [{low:+.3f}, {high:+.3f}]"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("age_only", type=Path)
    args = parser.parse_args()
    old, new = [career["load"](root, "released-420") for root in (args.baseline, args.age_only)]
    old_stages, new_stages = [stages["load"](root) for root in (args.baseline, args.age_only)]
    for seed in SEEDS:
        if any(old[seed, 1][key] != new[seed, 1][key] for key in BEFORE_FIRST_CAMP):
            raise ValueError(f"Released and treated season-one outcomes differ before the offseason for {seed}")
        if old_stages[seed, 1][RETENTION]["before"] != new_stages[seed, 1][RETENTION]["before"]:
            raise ValueError(f"First roster checkpoint before annual development differs for {seed}")

    print("| Measure | Released season 1 | Age-only season 1 | Released season 6 | Age-only season 6 | Paired drift change [95% interval] |")
    print("| --- | ---: | ---: | ---: | ---: | ---: |")
    for measure in METRICS:
        readings = [{key: career["metrics"](season)[measure] for key, season in rows.items()} for rows in (old, new)]
        points = [fmean(table[seed, age] for seed in SEEDS) for age in (1, 6) for table in readings]
        change = [(readings[1][seed, 6] - readings[1][seed, 1])
                  - (readings[0][seed, 6] - readings[0][seed, 1]) for seed in SEEDS]
        print(f"| {measure} | " + " | ".join(f"{value:.3f}" for value in points) + f" | {confidence(change)} |")

    print()
    print("| RB speed checkpoint | Contribution | Released | Age only | Paired change [95% interval] |")
    print("| --- | --- | ---: | ---: | ---: |")
    for phase in (RETENTION, CAMP):
        for name, column in (("Total", 0), ("Returning players", 1), ("Roster movement", 2)):
            before = stages["estimate"](old_stages, ("RB",), "speed", phase)[column]
            after = stages["estimate"](new_stages, ("RB",), "speed", phase)[column]
            changes = [
                stages["estimate"](new_stages, ("RB",), "speed", phase, seeds=(seed,))[column]
                - stages["estimate"](old_stages, ("RB",), "speed", phase, seeds=(seed,))[column]
                for seed in SEEDS
            ]
            label = stages["STAGES"][phase]
            print(f"| {label} | {name} | {before:+.3f} | {after:+.3f} | {confidence(changes)} |")


if __name__ == "__main__":
    main()
