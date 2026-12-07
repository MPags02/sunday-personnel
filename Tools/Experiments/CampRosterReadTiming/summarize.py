import json
import math
from pathlib import Path
import statistics
import sys

report = Path(sys.argv[1])
result = {}
for age, pairs in ((1, 4), (30, 6)):
    folder = report / f"age-{age}"
    timings = [[json.loads((folder / f"{arm}-{pair}.json").read_text())
                for pair in range(1, pairs + 1)] for arm in ("released", "candidate")]
    checkpoints = {(row["year"], row["freeAgents"]) for arm in timings for row in arm}
    assert len(checkpoints) == 1
    year, free_agents = checkpoints.pop()
    result[age] = {"year": year, "freeAgents": free_agents, "pairs": pairs}
    for step in ("userCutdown", "openingDay"):
        released, candidate = [[row[step] for row in arm] for arm in timings]
        assert all(math.isfinite(value) and value > 0 for value in released + candidate)
        changes = [after - before for before, after in zip(released, candidate)]
        result[age][step] = {"releasedMedian": statistics.median(released),
                             "candidateMedian": statistics.median(candidate),
                             "pairedMedianChange": statistics.median(changes),
                             "pairsFaster": sum(value < 0 for value in changes)}
(report / "summary.json").write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result, indent=2))
