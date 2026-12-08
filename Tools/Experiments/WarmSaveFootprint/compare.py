"""Validate paired whole saves and report phase samples in MiB."""

import json
import math
from pathlib import Path
import re
from statistics import median
import sys

root = Path(sys.argv[1])
arms = ("plain", "observed", "pooled")
stages = ("entry", "retiredHistory", "vaultSplit", "archivePages", "livePlist",
          "envelopePlist", "backup", "primaryWrite", "metadata")

print("# Warm-save footprint by phase\n")
print("Plain samples the whole warm save, observed adds phase boundaries, and pooled "
      "also drains a short autorelease pool after each existing plist encode.\n")
for age in (1, 30):
    trials = {arm: [json.loads((root / f"{age}-{arm}-{pair}.json").read_text()) for pair in (1, 2, 3)]
              for arm in arms}
    base = trials["plain"][0]
    for arm, rows in trials.items():
        for row in rows:
            assert row["age"] == age and row["arm"] == arm
            for key in ("originalBytes", "priorHash", "careerHash", "version"):
                assert row[key] == base[key], key
            assert all(re.fullmatch("[0-9a-f]{64}", row[key]) for key in ("priorHash", "careerHash", "currentHash"))
            assert row["backupHash"] == row["priorHash"] and row["originalBytes"] > 0 and row["version"] > 0
            assert math.isfinite(row["saveSeconds"]) and row["saveSeconds"] > 0
            trace = row["trace"]
            assert tuple(point["phase"] for point in trace) == (("entry",) if arm == "plain" else stages)
            assert sum(point["samples"] for point in trace) >= 3
            for point in trace:
                assert point["samples"] >= 2 and math.isfinite(point["seconds"]) and point["seconds"] >= 0
                assert 0 < max(point["firstBytes"], point["lastBytes"]) <= point["peakBytes"]
            assert math.isclose(sum(point["seconds"] for point in trace), row["saveSeconds"], abs_tol=0.05, rel_tol=0.05)

    def report(label, value, unit, layouts):
        columns = [median(value(row) for row in trials[arm]) for arm in layouts]
        delta = median(value(right) - value(left) for left, right in zip(trials[layouts[-2]], trials[layouts[-1]]))
        print("| " + label + " | " + " | ".join(f"{number:.2f} {unit}" for number in columns) + f" | {delta:+.2f} {unit} |")

    distinct = len({row["currentHash"] for rows in trials.values() for row in rows})
    print(f"## Season {age}\n")
    print(f"Prior bytes {base['originalBytes']:,}, format {base['version']}, distinct final file digests {distinct}. "
          "Each restored career and preceding backup matches.\n")
    print("| Measure | Plain | Observed | Pooled | Paired pooled minus observed |")
    print("| --- | ---: | ---: | ---: | ---: |")
    report("Peak footprint", lambda row: max(point["peakBytes"] for point in row["trace"]) / 2**20, "MiB", arms)
    report("Save time", lambda row: row["saveSeconds"] * 1000, "ms", arms)
    print("\n| Phase | Observed peak | Pooled peak | Paired change |")
    print("| --- | ---: | ---: | ---: |")
    for index, stage in enumerate(stages):
        report(stage, lambda row: row["trace"][index]["peakBytes"] / 2**20, "MiB", arms[1:])
    for arm in arms[1:]:
        largest = [max(row["trace"], key=lambda point: point["peakBytes"])["phase"] for row in trials[arm]]
        print(f"\nLargest sampled phase per {arm} pair: {', '.join(largest)}.")
    print()
