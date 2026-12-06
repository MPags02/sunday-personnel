import json
import statistics
import sys
from pathlib import Path

groups = {}
step_counts = set()
for line in Path(sys.argv[1]).read_text().splitlines():
    variant, trial, *times = line.split()
    steps = [float(time) for time in times]
    assert steps and all(time > 0 for time in steps)
    step_counts.add(len(steps))
    groups.setdefault(variant, []).append(sum(steps))

assert len(step_counts) == 1
assert set(groups) == {"baseline", "snapshot"}
assert all(len(values) == 4 for values in groups.values())
print(json.dumps({
    "steps": step_counts.pop(),
    "median": {variant: statistics.median(values) for variant, values in groups.items()},
    "trials": groups,
}, sort_keys=True))
