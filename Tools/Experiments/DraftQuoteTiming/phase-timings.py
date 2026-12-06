import json
import math
import statistics
import sys
from pathlib import Path

directory = Path(sys.argv[1])
pairs = int(sys.argv[2])
phase = sys.argv[3]
variants = tuple(sys.argv[4:]) or ("baseline", "snapshot")
groups = {}
offseason_steps = (
    "retention", "openFreeAgency", "sixBiddingRounds", "openDraft",
    "gmDraftPicks", "exhibitions", "cutdown", "calendarRollover",
)
offseasons = {}
step_counts = set()
for variant in variants:
    totals = []
    offseason_trials = []
    for trial in range(1, pairs + 1):
        path = directory / f"{variant}-{trial}.json"
        steps = json.loads(path.read_bytes())
        if (
            not isinstance(steps, list)
            or not steps
            or not all(type(step) in (int, float) and math.isfinite(step) and step > 0 for step in steps)
        ):
            raise ValueError(f"Invalid {phase} timing array in {path.name}: {steps!r}")
        step_counts.add(len(steps))
        totals.append(sum(steps))
        if phase == "offseason":
            offseason_trials.append(steps)
    groups[variant] = totals
    if offseason_trials:
        offseasons[variant] = offseason_trials

expected_steps = {"week": 1, "scheduled": 1, "spring": 6, "offseason": len(offseason_steps)}.get(phase)
if len(step_counts) != 1 or (expected_steps is not None and step_counts != {expected_steps}):
    raise ValueError(f"Inconsistent {phase} sample sizes: {sorted(step_counts)}")
summary = {
    "steps": step_counts.pop(),
    "median": {variant: statistics.median(values) for variant, values in groups.items()},
    "pairedDeltaFromBaseline": {
        variant: statistics.median(a - b for a, b in zip(values, groups["baseline"]))
        for variant, values in groups.items() if variant != "baseline"
    },
    "trials": groups,
}
if "retention" in groups and "primary" in groups:
    summary["pairedRetentionDeltaFromPrimary"] = statistics.median(
        retention - primary for retention, primary in zip(groups["retention"], groups["primary"])
    )
if phase == "offseason":
    summary["offseasonPhases"] = {
        step: {
            "median": {
                variant: statistics.median(trial[index] for trial in values)
                for variant, values in offseasons.items()
            },
            "pairedDeltaFromBaseline": {
                variant: statistics.median(
                    trial[index] - baseline[index]
                    for trial, baseline in zip(values, offseasons["baseline"])
                )
                for variant, values in offseasons.items() if variant != "baseline"
            },
        }
        for index, step in enumerate(offseason_steps)
    }
    if "retention" in offseasons and "primary" in offseasons:
        for index, step in enumerate(offseason_steps):
            summary["offseasonPhases"][step]["pairedRetentionDeltaFromPrimary"] = statistics.median(
                retention[index] - primary[index]
                for retention, primary in zip(offseasons["retention"], offseasons["primary"])
            )
print(json.dumps(summary, sort_keys=True))
