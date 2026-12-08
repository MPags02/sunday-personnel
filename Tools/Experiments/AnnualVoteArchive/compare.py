import json
import statistics
import sys
from pathlib import Path

folder = Path(sys.argv[1])
times, peaks = [], []
for pair in range(1, 4):
    control, candidate = [json.loads((folder / f"{pair}-{side}.json").read_text()) for side in ("released", "candidate")]
    if len(control) != 5 or len(candidate) != 5:
        raise ValueError("Expected five vote samples per process")
    peaks.append((max(row["processPeakRSSBytes"] for row in control),
                  max(row["processPeakRSSBytes"] for row in candidate)))
    for before, after in zip(control, candidate):
        if before["ballot"] != after["ballot"]:
            raise ValueError(f"Vote changed in pair {pair}")
        eligible = (before["eligibilityReads"], after["eligibilityReads"])
        honors = (before["honorArchiveReads"], after["honorArchiveReads"])
        if eligible != (3_000, 3_000):
            raise ValueError(f"Unexpected eligibility reads in pair {pair}: {eligible}")
        if honors != (56_000, 32_000):
            raise ValueError(f"Unexpected historical honor reads in pair {pair}: {honors}")
        times.append((before["elapsedMilliseconds"], after["elapsedMilliseconds"]))
old, new = zip(*times)
peak_old, peak_new = zip(*peaks)
peak_delta = statistics.median(right - left for left, right in peaks)
report = f"""# Annual Hall of Fame vote on a synthetic 8,000-player archive

All {len(times)} pairs produced identical votes. Eligibility read 3,000 filed histories in both arms. Historical honor reads fell from 56,000 to 32,000. The timed vote includes both passes.

| Measurement | Released | Candidate | Paired median change |
| --- | ---: | ---: | ---: |
| Full vote (ms) | {statistics.median(old):.3f} | {statistics.median(new):.3f} | {statistics.median(b-a for a,b in times):+.3f} |
| Process peak RSS (MiB) | {statistics.median(peak_old) / 2**20:.3f} | {statistics.median(peak_new) / 2**20:.3f} | {peak_delta / 2**20:+.3f} |
"""
(folder / "summary.md").write_text(report)
print(report)
