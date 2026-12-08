"""Summarize paired full-career cold opens and selected scouting files."""

import json
from pathlib import Path
from statistics import median
import sys

folder = Path(sys.argv[1])


def read(name):
    return json.loads((folder / (name + ".json")).read_text())


def changes(earlier, later):
    return median(b - a for a, b in zip(earlier, later))


print("# Filed inactive prospects in a complete career")
print()
print("The trial required equal complete careers, equal next-week outcomes, and byte-exact backups.")
print()
print("| Years | Filed prospects | Primary size change | Cold open change | Peak change | Retained change | Selected read change |")
print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: |")

for age in (15, 30):
    migration = read(f"{age}-migration")
    assert 0 < migration["filed"] <= migration["drafts"]
    assert migration["seconds"] > 0
    pairs = []
    for pair in range(1, 5):
        samples = [read(f"{age}-{arm}-{pair}") for arm in ("control", "filed")]
        for arm, sample in zip(("control", "filed"), samples):
            assert sample["label"] == arm
            assert sample["years"] == age and sample["player"] == migration["player"]
            for metric in ("bytes", "peakBytes", "retainedBytes", "openSeconds", "selectedSeconds"):
                assert sample[metric] > 0
        pairs.append(samples)
    control, filed = zip(*pairs)

    def delta(field, unit):
        return changes([row[field] for row in control], [row[field] for row in filed]) * unit

    assert len({sample["bytes"] for sample in control}) == len({sample["bytes"] for sample in filed}) == 1
    print(f"| {age} | {migration['filed']:,} of {migration['drafts']:,} | {delta('bytes', 1e-6):+.3f} MB | "
          f"{delta('openSeconds', 1):+.3f} s | {delta('peakBytes', 2 ** -20):+.2f} MiB | "
          f"{delta('retainedBytes', 2 ** -20):+.2f} MiB | {delta('selectedSeconds', 1000):+.3f} ms |")

print()
for age in (15, 30):
    migration = read(f"{age}-migration")
    control = read(f"{age}-control-warm")
    filed = read(f"{age}-filed-warm")
    assert control["label"] == "control" and filed["label"] == "filed"
    assert control["saveSeconds"] > 0 and filed["saveSeconds"] > 0
    print(f"- Age {age} converted in {migration['seconds']:.3f} s. Its one paired warm save changed "
          f"{filed['saveSeconds'] - control['saveSeconds']:+.3f} s.")
