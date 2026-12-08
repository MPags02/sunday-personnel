"""Reconcile the three reader timings on the same retired histories."""

import json
import math
from pathlib import Path
import re
from statistics import median
import sys

root = Path(sys.argv[1])
conditions = {1: (64, 64), 30: (5870, 44732)}
timings = {
    "V8 reader": "selectedLegacySeconds",
    "Reconstructed compact reader": "selectedIndexedSeconds",
    "Direct compact reader": "selectedDirectSeconds",
}
invariants = (
    "age", "writer", "players", "seasons", "sourceBytes", "sourceSHA256", "legacyRetiredBytes",
    "indexedRetiredBytes", "legacyRawBytes", "indexedRawBytes", "selectedPlayers", "selectedRows", "indexedSHA256",
)
print("# Direct selected retired-player history reads")
print()
print("Both compact readers use the same single-pass encoded section. Every typed season matched V8 before timing.")
print()
print("| Career age | Players in archive | Seasons in archive | Selected players | Selected seasons | V8 section bytes | Indexed section bytes |")
print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
by_age = {}
for age, expected in conditions.items():
    samples = [json.loads((root / f"{age}-{pair}.json").read_text()) for pair in (1, 2)]
    reference = samples[0]
    assert reference["age"] == age and reference["writer"] == "single-pass"
    assert (reference["players"], reference["seasons"]) == expected
    for key in ("sourceSHA256", "indexedSHA256"):
        assert re.fullmatch("[0-9a-f]{64}", reference[key])
    assert all(all(row[key] == reference[key] for key in invariants) for row in samples)
    assert 0 < reference["indexedRetiredBytes"] < reference["legacyRetiredBytes"]
    assert reference["selectedPlayers"] == 32 and 32 <= reference["selectedRows"] <= reference["seasons"]
    for sample in samples:
        for key in timings.values():
            assert len(sample[key]) == 6 and all(math.isfinite(seconds) and seconds > 0 for seconds in sample[key])
    print(f"| {age} | {reference['players']:,} | {reference['seasons']:,} | {reference['selectedPlayers']} | "
          f"{reference['selectedRows']} | {reference['legacyRetiredBytes']:,} | {reference['indexedRetiredBytes']:,} |")
    by_age[age] = samples

print()
print("| Career age | Reader | Median time for selected reads | Paired change against V8 | Paired change against compact reconstruction |")
print("| ---: | --- | ---: | ---: | ---: |")
for age, samples in by_age.items():
    observations = {key: [seconds for sample in samples for seconds in sample[key]] for key in timings.values()}
    for name, key in timings.items():
        times = observations[key]
        versus_v8 = median(value - old for value, old in zip(times, observations["selectedLegacySeconds"]))
        versus_compact = median(value - old for value, old in zip(times, observations["selectedIndexedSeconds"]))
        print(f"| {age} | {name} | {median(times) * 1000:.2f} ms | {versus_v8 * 1000:+.2f} ms | {versus_compact * 1000:+.2f} ms |")
print()
print("Each checkpoint used two fresh processes. Each process ran every ordering of the three readers on the same player IDs.")
