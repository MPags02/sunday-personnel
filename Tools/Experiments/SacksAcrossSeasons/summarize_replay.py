"""Report paired sack-rate and pressure changes from the opening-roster replay."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import fmean


ARMS = ("opening", "passers", "blockers", "rushers", "combined")


def rates(totals):
    return {
        "sackRate": totals["sacks"] / (totals["attempts"] + totals["sacks"]),
        "pressureRate": totals["pressuredDropbacks"] / totals["chartedDropbacks"],
        "sacksOnChartedPressure": totals["pressuredSacks"] / totals["pressuredDropbacks"],
        "throwTime": totals["throwSeconds"] / totals["timedThrows"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("results", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    seeds = defaultdict(dict)
    with args.results.open() as stream:
        for line in stream:
            row = json.loads(line)
            seed, arm = row["seed"], row["arm"]
            results = row["results"]
            if row["games"] != 272 or arm in seeds[seed]:
                raise ValueError(f"Expected one complete regular season for {seed} {arm}.")
            if results["pressuredSacks"] > min(results["sacks"], results["pressuredDropbacks"]):
                raise ValueError(f"Pressure result exceeds its denominator for {seed} {arm}.")
            seeds[seed][arm] = results
    if not seeds or any(set(arms) != set(ARMS) for arms in seeds.values()):
        raise ValueError("Every calendar must have all five arms.")
    per_seed = {seed: {arm: rates(totals) for arm, totals in arms.items()} for seed, arms in seeds.items()}
    summary = {}
    for arm in ARMS:
        totals = Counter()
        for calendar in seeds.values():
            totals.update(calendar[arm])
        changes = {name: fmean(calendar[arm][name] - calendar["opening"][name] for calendar in per_seed.values())
                   for name in rates(totals)}
        summary[arm] = {"counts": totals, "rates": rates(totals), "meanPairedChange": changes}
    output = {"engineRevision": args.revision, "calendars": per_seed, "summary": summary}
    args.output.write_text(json.dumps(output, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
