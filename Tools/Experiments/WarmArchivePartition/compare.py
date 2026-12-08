import json
import statistics
import sys
from pathlib import Path

root = Path(sys.argv[1])
lines = ["# Matched warm autosaves", ""]
for fixture in ("review-731", "camp-731"):
    metrics = {"splitMs": [], "saveMs": []}
    for index in range(1, 4):
        before, after = [json.loads((root / f"{fixture}-{index}-{arm}.json").read_text())
                         for arm in ("baseline", "candidate")]
        for key in ("film", "playoff", "retirees", "original", "edited"):
            if before[key] != after[key]:
                raise ValueError(f"{fixture} pair {index} differs at {key}")
        if any(len(result["samples"]) != 8 or result["original"] == result["edited"] for result in (before, after)):
            raise ValueError(f"{fixture} pair {index} is incomplete")
        for original, candidate in zip(before["samples"], after["samples"]):
            for key in metrics:
                metrics[key].append((original[key], candidate[key]))
    lines += [f"## {fixture}", "", f"{before['film']} films, {before['playoff']} playoff books, {before['retirees']} retirees.", ""]
    for key, pairs in metrics.items():
        original, candidate = zip(*pairs)
        change = statistics.median(after - before for before, after in pairs)
        lines.append(f"- {key}: {statistics.median(original):.3f} → {statistics.median(candidate):.3f} ms. "
                     f"Paired median change {change:+.3f} ms across {len(pairs)} saves.")
    lines.append("")
report = "\n".join(lines)
(root / "summary.md").write_text(report)
print(report)
