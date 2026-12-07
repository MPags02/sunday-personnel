import json
import math
from pathlib import Path
import statistics
import sys

folder = Path(sys.argv[1])
arms = ("control", "candidate")
samples = {arm: [json.loads((folder / f"{arm}-{pair}.json").read_text())
                 for pair in range(1, 7)] for arm in arms}
sizes = {sample["exportedBytes"] for batch in samples.values() for sample in batch}
assert len(sizes) == 1
for arm, warm_decodes in (("control", 1), ("candidate", 0)):
    for sample in samples[arm]:
        assert sample["firstDecodes"] == 1 and sample["newlyClosedDecodes"] == warm_decodes, sample
        for key in ("firstSeconds", "newlyClosedSeconds"):
            assert math.isfinite(sample[key]) and sample[key] > 0, sample
summary = {"exportedBytes": sizes.pop(), "pairs": 6}
for key in ("firstSeconds", "newlyClosedSeconds"):
    control, candidate = [[row[key] for row in samples[arm]] for arm in arms]
    summary[key] = {"controlMedian": statistics.median(control), "candidateMedian": statistics.median(candidate),
                    "pairedMedianChange": statistics.median(after - before for before, after in zip(control, candidate))}
(folder / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
print(json.dumps(summary, indent=2))
