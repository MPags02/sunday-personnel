import json
import math
import statistics
import sys
from pathlib import Path

pairs = int(sys.argv[2])
phase = sys.argv[3]
groups = {}
step_counts = set()
for line in Path(sys.argv[1]).read_text().splitlines():
    variant, trial, *times = line.split()
    steps = [float(time) for time in times]
    if not steps or not all(math.isfinite(time) and time > 0 for time in steps):
        raise ValueError(f"Invalid {phase} timings for {variant} trial {trial}")
    step_counts.add(len(steps))
    groups.setdefault(variant, []).append(sum(steps))

assert len(step_counts) == 1
assert set(groups) == {"baseline", "snapshot"}
assert all(len(values) == pairs for values in groups.values())
if phase != "draft":
    assert step_counts == {{"week": 1, "spring": 6}[phase]}
print(json.dumps({
    "steps": step_counts.pop(),
    "median": {variant: statistics.median(values) for variant, values in groups.items()},
    "trials": groups,
}, sort_keys=True))
