import json
from pathlib import Path
from statistics import median
import sys

root = Path(sys.argv[1])
lines = ["# Spring retirement archive comparison", ""]
for count in (0, 8_000):
    timings = {"appendMilliseconds": [], "retentionMilliseconds": []}
    for pair in (1, 2, 3):
        old, new = [json.loads((root / f"{count}-{pair}-{arm}.json").read_text())
                    for arm in ("released", "candidate")]
        if len(old) != 4 or len(new) != 4:
            raise ValueError("Four samples are required per process")
        for before, after in zip(old, new):
            for key in ("careerDigest", "previousCount", "clubDepartures", "unsignedDepartures"):
                if before[key] != after[key]:
                    raise ValueError(f"{count} records in pair {pair} differ at {key}")
            if before["previousCount"] != count:
                raise ValueError("Unexpected trial checkpoint")
            for key in timings:
                timings[key].append((before[key], after[key]))
    lines += [
        f"## {count:,} previous retirements", "",
        f"Each run recorded {before['clubDepartures']} signed and {before['unsignedDepartures']} unsigned departures.",
        "",
    ]
    for metric, paired in timings.items():
        old, new = zip(*paired)
        change = median(candidate - release for release, candidate in paired)
        lines.append(f"- {metric}. Released {median(old):.3f} ms, candidate {median(new):.3f} ms. "
                     f"Paired change {change:+.3f} ms across {len(paired)} retention runs.")
    lines.append("")
report = "\n".join(lines)
(root / "summary.md").write_text(report)
print(report)
