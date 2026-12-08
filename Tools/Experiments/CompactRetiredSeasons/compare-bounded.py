"""Compare the bounded mixed archive rebuild with an ordinary V8 retired-section rebuild."""

import json
import math
import re
from pathlib import Path
from statistics import median
import sys


root = Path(sys.argv[1])
ages = {1: (64, 64), 30: (5870, 44732)}
stable_fields = (
    "age", "sourceSHA256", "sourceBytes", "players", "seasons", "playerLimit", "byteLimit",
    "v8SectionBytes", "v8RebuiltBytes", "v8Checksum",
)
timing_fields = ("migrationSeconds", "encodeSeconds", "reopenSeconds")


def valid_time(value):
    return math.isfinite(value) and value > 0


def validate(sample, age):
    assert sample["age"] == age and (sample["players"], sample["seasons"]) == ages[age]
    assert sample["playerLimit"] == 128 and sample["byteLimit"] == 512 * 1024
    assert re.fullmatch(r"[a-f0-9]{64}", sample["sourceSHA256"]) and valid_time(sample["v8RebuildSeconds"])
    assert sample["sourceBytes"] > sample["v8SectionBytes"] > 0 and sample["v8RebuiltBytes"] > 0
    assert len(sample["rounds"]) == (1 if age == 1 else 12)
    remaining = sample["players"]
    previous = []
    for step, row in enumerate(sample["rounds"], 1):
        assert row["step"] == step
        assert 0 < row["convertedPlayers"] <= sample["playerLimit"]
        assert 0 < row["sourceBytes"] <= sample["byteLimit"] and row["bytes"] > 0
        remaining -= row["convertedPlayers"]
        assert row["remainingPlayers"] == remaining >= 0
        assert all(valid_time(row[field]) for field in timing_fields)
        assert len(row["compactChecksums"]) == step
        assert all(re.fullmatch(r"[a-f0-9]{64}", value) for value in row["compactChecksums"])
        assert row["compactChecksums"][:-1] == previous
        previous = row["compactChecksums"]
    if age == 1:
        assert remaining == 0


print("# Bounded compact retired history on Apple Silicon\n")
print("This comparison measures the retired section. The original writer re-encodes the full V8 section. "
      "The mixed writer migrates up to 128 players and 512 KiB of their original season data per rebuild, "
      "then re-encodes the legacy remainder and reuses the earlier compact pages. "
      "Each age uses two fresh processes, with V8 measured first in one and last in the other.\n")
print("| Age | Rebuild | Converted so far | Remaining legacy | Mixed bytes | V8 section rebuild | New index work | Whole mixed section rebuild | Mixed section reopen |")
print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
sizes = {}
for age in ages:
    samples = [json.loads((root / f"{age}-{pair}.json").read_text()) for pair in (1, 2)]
    for sample in samples:
        validate(sample, age)
    assert [sample["baselineFirst"] for sample in samples] == [True, False]
    assert all(samples[0][key] == samples[1][key] for key in stable_fields)
    baseline = median(sample["v8RebuildSeconds"] for sample in samples)
    for first, second in zip(*(sample["rounds"] for sample in samples)):
        assert {key: value for key, value in first.items() if key not in timing_fields} == {
            key: value for key, value in second.items() if key not in timing_fields
        }
        migration = median(row["migrationSeconds"] for row in (first, second))
        whole = median(row["migrationSeconds"] + row["encodeSeconds"] for row in (first, second))
        reopen = median(row["reopenSeconds"] for row in (first, second))
        print(f"| {age} | {first['step']} | {samples[0]['players'] - first['remainingPlayers']:,} | "
              f"{first['remainingPlayers']:,} | {first['bytes']:,} | {baseline:.3f} s | "
              f"{migration:.3f} s | {whole:.3f} s | {reopen:.3f} s |")
    sizes[age] = samples[0]["v8SectionBytes"]

print()
for age, size in sizes.items():
    print(f"At age {age}, the saved V8 retired payload occupied {size:,} bytes. "
          "The mixed byte count includes its per-page metadata.")
print("Both layouts retain the complete histories.")
