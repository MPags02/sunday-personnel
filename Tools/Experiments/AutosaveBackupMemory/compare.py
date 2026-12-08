"""Pair warm saves and check exact recovery before reporting memory."""

import json
import math
from pathlib import Path
import re
from statistics import median
import sys

root = Path(sys.argv[1])
print("# Warm autosave backup memory")
print()
print("Each process resumed the same primary and saved the same next week. Each backup matched the original checkpoint bytes.")
print()
print("| Career age | Prior bytes | Pairs | Measure | Current median | Streamed median | Paired change |")
print("| ---: | ---: | ---: | --- | ---: | ---: | ---: |")
for age in (1, 30):
    arms = {arm: [json.loads((root / f"{age}-{arm}-{pair}.json").read_text()) for pair in (1, 2, 3)]
            for arm in ("baseline", "streamed")}
    baseline, streamed = arms.values()
    reference = baseline[0]
    for arm, records in arms.items():
        for result in records:
            assert result["age"] == age and result["arm"] == arm
            for key in ("priorHash", "careerHash", "originalBytes"):
                assert result[key] == reference[key]
            assert re.fullmatch("[0-9a-f]{64}", result["priorHash"])
            assert re.fullmatch("[0-9a-f]{64}", result["careerHash"])
            assert result["backupHash"] == result["priorHash"]
            assert result["promotions"] == (1 if arm == "streamed" else 0)
            assert result["samples"] >= 3
            assert result["originalBytes"] > 0 and result["peakBytes"] > 0
            assert result["peakBytes"] >= max(result["beforeSaveBytes"], result["afterSaveBytes"])
            assert math.isfinite(result["saveSeconds"]) and result["saveSeconds"] > 0

    for label, key, scale, unit in (
        ("Save-window peak footprint", "peakBytes", 1 / 2**20, "MiB"),
        ("Save latency", "saveSeconds", 1000, "ms"),
    ):
        left, right = ([result[key] for result in arm] for arm in (baseline, streamed))
        change = median(b - a for a, b in zip(left, right))
        print(f"| {age} | {reference['originalBytes']:,} | 3 | {label} | {median(left)*scale:.2f} {unit} | "
              f"{median(right)*scale:.2f} {unit} | {change*scale:+.2f} {unit} |")
print()
print("The 2 ms physical-footprint sampler ran during each complete save. Each streamed run recorded one successful backup promotion.")
