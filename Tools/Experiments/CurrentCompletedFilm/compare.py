"""Summarize exact paired completed-film opens on the current save envelope."""

from pathlib import Path
import json
import math
from statistics import median
import sys

directory = Path(sys.argv[1])


def read(name):
    return json.loads((directory / (name + ".json")).read_text())


print("# Completed-film playback on current saves")
print()
print("The native checks require identical full careers and next-week careers and byte-exact recovery copies.")
print()
print("| Age | Metric | Control median | Filed median | Paired median change | Filed improved |")
print("| ---: | --- | ---: | ---: | ---: | ---: |")

for age in (15, 30):
    migration = read(f"{age}-migration")
    pairs = []
    for pair in range(1, 5):
        rows = [read(f"{age}-{arm}-{pair}") for arm in ("control", "filed")]
        assert [row["label"] for row in rows] == ["control", "filed"]
        assert all(row["years"] == age and row["filmID"] == migration["filmID"] for row in rows)
        assert rows[0]["clips"] == rows[1]["clips"] > 0
        pairs.append(rows)
    for key, label, units, scale in (
        ("openSeconds", "Cold open", "s", 1),
        ("playbackSeconds", "Selected repeat playback", "ms", 1000),
        ("retainedBytes", "Retained footprint", "MiB", 2 ** -20),
        ("peakBytes", "Peak footprint", "MiB", 2 ** -20),
        ("archiveBytes", "Primary save", "MB", 1e-6),
    ):
        left = [control[key] * scale for control, _ in pairs]
        right = [filed[key] * scale for _, filed in pairs]
        assert all(math.isfinite(value) and value > 0 for value in left + right)
        changes = [filed - control for control, filed in zip(left, right)]
        print(f"| {age} | {label} | {median(left):.3f} {units} | {median(right):.3f} {units} | "
              f"{median(changes):+.3f} {units} | {sum(delta < 0 for delta in changes)}/4 |")

print()
for age in (15, 30):
    migration = read(f"{age}-migration")
    assert migration["milliseconds"] > 0
    writes = [read(f"{age}-{arm}-warm") for arm in ("control", "filed")]
    assert [row["label"] for row in writes] == ["control", "filed"]
    control, filed = [row["elapsedSeconds"] for row in writes]
    assert control > 0 and filed > 0
    print(f"- Age {age} migrated in {migration['milliseconds']:.1f} ms. Its single matched warm save "
          f"changed {filed - control:+.3f} s.")
