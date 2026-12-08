"""Verify and summarize matched Personnel briefing timing samples."""
import json
from pathlib import Path
from statistics import median
import sys

root = Path(sys.argv[1])
print("# Personnel briefing annotations on Apple Silicon")
print()
print("Full briefing timing matches the existing iPhone caller. Latest-16 timing compares the current caller's")
print("full render and suffix with the explicit limit API available to a later caller.")
print()
print("| Fixture | Scope | Lines | Baseline median | Review median | Paired median review change |")
print("| --- | --- | ---: | ---: | ---: | ---: |")


def read(name, arm, pair):
    row = json.loads((root / f"{name}-{arm}-{pair}.json").read_text())
    assert 0 < row["annotatedCount"] <= row["fullCount"] <= 100
    assert row["fullCount"] >= row["visibleCount"] == 16
    for field in ("fullNanoseconds", "visibleNanoseconds"):
        assert len(row[field]) == 12 and all(isinstance(n, int) and n > 0 for n in row[field])
    return row


for name in ("week1-918", "review-731"):
    baseline = [read(name, "baseline", pair) for pair in range(1, 5)]
    review = [read(name, "review", pair) for pair in range(1, 5)]
    for key in ("fullCount", "visibleCount", "annotatedCount"):
        assert all(row[key] == baseline[0][key] for row in baseline + review), key
    for title, key, count in (("Full briefing", "fullNanoseconds", "fullCount"),
                              ("Latest 16", "visibleNanoseconds", "visibleCount")):
        old = [median(row[key]) / 1_000_000 for row in baseline]
        new = [median(row[key]) / 1_000_000 for row in review]
        changes = [b - a for a, b in zip(old, new)]
        print(f"| {name} | {title} | {baseline[0][count]} | {median(old):.3f} ms | "
              f"{median(new):.3f} ms | {median(changes):+.3f} ms |")
