import json
from pathlib import Path
from statistics import median
import sys

folder = Path(sys.argv[1])
opening, starts, totals = [], [], []
for index in range(1, 7):
    released, candidate = [json.loads((folder / f"{index}-{arm}.json").read_text())
                           for arm in ("released", "candidate")]
    for field in ("pickedIDs", "careerSHA256"):
        if released[field] != candidate[field]:
            raise ValueError(f"Complete draft mismatch in pair {index} at {field}")
    before, after = [result["gmTurnSeconds"] for result in (released, candidate)]
    if not before or len(before) != len(after):
        raise ValueError(f"GM turn mismatch in pair {index}")
    opening.append((released["openDraftSeconds"], candidate["openDraftSeconds"]))
    starts.extend(zip(before, after))
    totals.append((sum(before), sum(after)))
lines = ["# Matched draft-clock prospect scans", "",
         "All six pairs selected the same players and produced identical full-career digests.", "",
         "| Span | Released median | Candidate median | Paired change |",
         "| --- | ---: | ---: | ---: |"]
for label, pairs in (("Open the draft", opening), ("Each GM turn", starts), ("All GM turns in the draft", totals)):
    before, after = zip(*pairs)
    lines.append(f"| {label} | {median(before) * 1000:.3f} ms | {median(after) * 1000:.3f} ms | "
                 f"{median(b - a for a, b in pairs) * 1000:+.3f} ms |")
summary = "\n".join(lines) + "\n"
(folder / "summary.md").write_text(summary)
print(summary)
