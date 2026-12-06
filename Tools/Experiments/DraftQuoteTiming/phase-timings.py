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
step_counts = set()
for variant in variants:
    totals = []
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
    groups[variant] = totals

expected_steps = {"week": 1, "scheduled": 1, "spring": 6}.get(phase)
if len(step_counts) != 1 or (expected_steps is not None and step_counts != {expected_steps}):
    raise ValueError(f"Inconsistent {phase} sample sizes: {sorted(step_counts)}")
print(json.dumps({
    "steps": step_counts.pop(),
    "median": {variant: statistics.median(values) for variant, values in groups.items()},
    "pairedDeltaFromBaseline": {
        variant: statistics.median(a - b for a, b in zip(values, groups["baseline"]))
        for variant, values in groups.items() if variant != "baseline"
    },
    "trials": groups,
}, sort_keys=True))
