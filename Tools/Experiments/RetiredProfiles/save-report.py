import json
import statistics
import sys
from pathlib import Path

rows = json.loads(Path(sys.argv[1]).read_text())
first = {}
samples = {"control": {}, "packed": {}}
for row in rows:
    arm, pair = row["arm"], row["pair"]
    if pair:
        assert pair not in samples[arm]
        samples[arm][pair] = row
    else:
        assert arm not in first
        first[arm] = row
assert set(first) == set(samples)
assert set(samples["control"]) == set(samples["packed"]) == set(range(1, 13))
fields = list(samples["control"][1]["phases"])
expected = {
    "filed histories", "vault split", "vault reuse check", "active history pages", "vault encoding",
    "retired history page", "live plist and envelope assembly", "envelope plist encoding",
    "read previous primary", "validate previous primary", "backup write", "primary write",
    "cache new primary signature", "shelf summary", "return from write",
}
assert set(fields) == expected

for row in rows:
    assert set(row["phases"]) == expected
    for duration in ("wall", "cpu"):
        assert abs(sum(value[duration] for value in row["phases"].values()) - row["whole"][duration]) < 1e-6
print("| Reuse on warm saves | V8 | Packed |")
print("| --- | ---: | ---: |")
for key, label in (
    ("vaultReused", "Season vault"),
    ("activePlayerPagesReused", "Active player pages"),
    ("retiredHistoryReused", "Retired season history"),
):
    control, packed = [sum(row[key] for row in samples[arm].values()) for arm in ("control", "packed")]
    print(f"| {label} | {control}/12 | {packed}/12 |")
print()
print("| Phase | V8 wall median | Packed wall median | Paired wall change | Paired CPU change | Packed wall lower |")
print("| --- | ---: | ---: | ---: | ---: | ---: |")
ordered = [
    "filed histories", "vault split", "vault reuse check", "active history pages", "vault encoding",
    "retired history page", "live plist and envelope assembly", "envelope plist encoding",
    "read previous primary", "validate previous primary", "backup write", "primary write",
    "cache new primary signature", "shelf summary", "return from write",
]
for phase in ["complete autosave", *ordered]:
    grouped = [
        [samples[arm][pair]["whole"] if phase == "complete autosave" else samples[arm][pair]["phases"][phase]
         for pair in range(1, 13)]
        for arm in ("control", "packed")
    ]
    original, packed = grouped
    wall = [1_000 * (b["wall"] - a["wall"]) for a, b in zip(original, packed, strict=True)]
    cpu = [1_000 * (b["cpu"] - a["cpu"]) for a, b in zip(original, packed, strict=True)]
    wall_medians = [1_000 * statistics.median(row["wall"] for row in arm) for arm in grouped]
    print(f"| {phase} | {wall_medians[0]:,.2f} ms | {wall_medians[1]:,.2f} ms |"
          f" {statistics.median(wall):+,.2f} ms | {statistics.median(cpu):+,.2f} ms | {sum(delta < 0 for delta in wall)}/12 |")

first_before, first_after = [first[arm]["whole"]["wall"] * 1_000 for arm in ("control", "packed")]
print()
print(f"First autosave after the same Week 1 advance: {first_before:,.2f} ms V8, {first_after:,.2f} ms packed.")
print("All measured warm saves use the same resumed Week 2 careers in one process, alternating execution order.")
