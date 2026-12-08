import json
import statistics
import sys
from pathlib import Path

folder = Path(sys.argv[1])
times = []
for pair in range(1, 4):
    control, candidate = [json.loads((folder / f"{pair}-{side}.json").read_text()) for side in ("released", "candidate")]
    if len(control) != 5 or len(candidate) != 5:
        raise ValueError("Expected five vote samples per process")
    for before, after in zip(control, candidate):
        if before["ballot"] != after["ballot"]:
            raise ValueError(f"Vote changed in pair {pair}")
        eligible = (before["eligibilityReads"], after["eligibilityReads"])
        honors = (before["honorArchiveReads"], after["honorArchiveReads"])
        if eligible != (8_000, 3_000):
            raise ValueError(f"Unexpected eligibility reads in pair {pair}: {eligible}")
        if honors != (56_000, 56_000):
            raise ValueError(f"Unexpected historical honor reads in pair {pair}: {honors}")
        times.append((before["elapsedMilliseconds"], after["elapsedMilliseconds"]))
old, new = zip(*times)
report = f"""# Annual Hall of Fame vote on a synthetic 8,000-player archive

All {len(times)} pairs produced identical votes. Eligibility reads fell from 8,000 to 3,000. Historical honor scoring read 56,000 filed histories in both arms. The timed vote includes both passes.

| Measurement | Released | Candidate | Paired median change |
| --- | ---: | ---: | ---: |
| Full vote (ms) | {statistics.median(old):.3f} | {statistics.median(new):.3f} | {statistics.median(b-a for a,b in times):+.3f} |
"""
(folder / "summary.md").write_text(report)
print(report)
