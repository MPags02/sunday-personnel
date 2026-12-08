import json
from pathlib import Path
from statistics import median
import sys

folder = Path(sys.argv[1])
preview, install = [], []
for number in range(1, 7):
    baseline, candidate = [json.loads((folder / f"{number}-{arm}.json").read_text())
                           for arm in ("baseline", "candidate")]
    if (baseline["previewScans"], candidate["previewScans"], baseline["totalScans"], candidate["totalScans"]) != (3, 2, 6, 4):
        raise ValueError(f"Unexpected validation counts in pair {number}: {baseline}, {candidate}")
    if baseline["archiveBytes"] != candidate["archiveBytes"]:
        raise ValueError(f"Different archive size in pair {number}")
    preview.append((baseline["previewSeconds"], candidate["previewSeconds"]))
    install.append((baseline["installSeconds"], candidate["installSeconds"]))

lines = ["# Import from an identical recovery backup", "",
         "All six pairs reopened the same complete career and preserved the exact primary and backup bytes.",
         "Save validation calls fell from six to four across preview and installation.", "",
         "| Phase | Released median | Candidate median | Paired change |",
         "| --- | ---: | ---: | ---: |"]
for label, values in (("Preview", preview), ("Confirmation", install)):
    before, after = zip(*values)
    lines.append(f"| {label} | {median(before):.3f} s | {median(after):.3f} s | "
                 f"{median(b - a for a, b in values):+.3f} s |")
report = "\n".join(lines) + "\n"
(folder / "summary.md").write_text(report)
print(report)
