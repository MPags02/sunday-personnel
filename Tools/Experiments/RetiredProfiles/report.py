import json
import statistics
import sys
from pathlib import Path

root = Path(sys.argv[1])
age = int(sys.argv[2])


def load(name):
    return json.loads((root / f"{name}.json").read_text())


migration = load("migration")
verified = load("verification")
assert migration["age"] == verified["age"] == age and migration["exactBackup"]
assert migration["profiles"] > 0 and verified["equalCareer"] and verified["exportAndImport"]
assert verified["damagedDirectories"] == verified["damagedProfileGroups"] == 1 and verified["futureRejected"]
print(f"Season {age} · {migration['profiles']:,} archived retired profiles")
print(f"First conversion: {migration['seconds']:.3f} s · {migration['bytes'] / 2**20:.2f} MiB")
print()
print("| Measure | V8 median | Packed median | Median paired change | Packed lower |")
print("| --- | ---: | ---: | ---: | ---: |")
base = [load(f"control-{pair}") for pair in range(1, 7)]
packed = [load(f"packed-{pair}") for pair in range(1, 7)]
for reference, archive in zip(base, packed, strict=True):
    assert reference["arm"] == "control" and archive["arm"] == "packed"
    assert reference["age"] == archive["age"] == age
    assert reference["retireeCount"] == archive["retireeCount"]
    assert reference["filedCount"] == 0 and archive["filedCount"] == migration["profiles"]
    assert reference["firstVersion"] == reference["secondVersion"] == 8
    assert archive["firstVersion"] == archive["secondVersion"] == 9001
    assert reference["identicalWarmVault"] and archive["identicalWarmVault"]
    for row in (reference, archive):
        row["retained"] = row["openedFootprint"] - row["initialFootprint"]

for name, key in (
    ("Cold open", "openSeconds"), ("Read directory", "identitySeconds"),
    ("Read twelve profiles", "selectedReadSeconds"), ("Advance one week", "weekSeconds"),
    ("Autosave after advance", "saveSeconds"), ("Warm repeated autosave", "warmSaveSeconds"),
    ("Retained above starting footprint", "retained"), ("Cold open peak", "openPeak"),
    ("Peak through advance", "weekPeak"), ("Peak through first autosave", "savePeak"),
    ("Whole checkpoint", "checkpointBytes"),
):
    scale, unit = (1_000, "ms") if key.endswith("Seconds") else (2**-20, "MiB")
    original, revised = ([row[key] * scale for row in arm] for arm in (base, packed))
    pairs = [b - a for a, b in zip(original, revised, strict=True)]
    print(f"| {name} | {statistics.median(original):,.2f} {unit} | {statistics.median(revised):,.2f} {unit} |"
          f" {statistics.median(pairs):+,.2f} {unit} | {sum(d < 0 for d in pairs)}/6 |")
print()
print("All pairs preserved the prior primary bytes as the backup and reused the exact vault at a repeated save.")
print("Verified complete matching careers after Week 2, export and import, both corruption paths, and newer-version protection.")
if age == 2:
    rollover = load("rollover")
    assert rollover["oldYears"] == age and rollover["newYears"] == age + 1
    assert rollover["reusedSegments"] > 0 and rollover["newProfiles"] > 0
    print(f"Through season rollover, retained {rollover['reusedSegments']} existing archive segment(s)"
          f" and added {rollover['newProfiles']} retired profiles.")
