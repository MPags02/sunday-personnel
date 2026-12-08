import json
import math
from pathlib import Path
import statistics
import sys

directory = Path(sys.argv[1])
arms = ("baseline", "candidate")
phases = ("gmPicks", "veteranScans")
result = {}
for age, pairs in ((1, 4), (30, 6)):
    records = {}
    for arm in arms:
        records[arm] = [
            json.loads((directory / f"age-{age}" / f"{arm}-{pair}.json").read_text())
            for pair in range(1, pairs + 1)
        ]
    for phase in phases:
        counts = set()
        totals = []
        for arm in arms:
            readings = []
            for record in records[arm]:
                if set(record) != set(phases):
                    raise ValueError(f"Invalid timing schema for season {age}")
                steps = record[phase]
                if not steps or not all(math.isfinite(step) and step > 0 for step in steps):
                    raise ValueError(f"Missing or invalid {phase} timing for season {age}")
                counts.add(len(steps))
                readings.append(sum(steps))
            totals.append(readings)
        if len(counts) != 1 or (phase == "veteranScans" and counts != {32}):
            raise ValueError(f"Different numbers of {phase} steps at season {age}")
        differences = [candidate - baseline for baseline, candidate in zip(*totals)]
        result.setdefault(age, {})[phase] = {
            "steps": counts.pop(),
            "baselineSeconds": totals[0],
            "candidateSeconds": totals[1],
            "pairedMedianChangeSeconds": statistics.median(differences),
            "pairsFaster": sum(delta < 0 for delta in differences),
        }
(directory / "summary.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
print(json.dumps(result, indent=2, sort_keys=True))
