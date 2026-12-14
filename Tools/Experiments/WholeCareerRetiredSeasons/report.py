import json
import random
from pathlib import Path
from statistics import median
import sys

result = json.loads(Path(sys.argv[1]).read_text())
age = result["age"]
assert result["seasonRows"] >= result["retired"] >= result["convertedInitially"] > 0
assert result["convertedInitially"] <= 128 and 0 < result["convertedOnRollover"] <= 128
assert 0 < result["firstBatchSourceBytes"] <= 524_288 and result["validatedRecoveryCases"] == 2
print(f"# Bounded retired-season archive after {age} completed seasons\n")
print(f"Matched {result['retired']:,} histories with {result['seasonRows']:,} season lines. "
      f"Converted {result['convertedInitially']} players initially and {result['convertedOnRollover']} at the next rollover. "
      "The original compact batch survived the rollover unchanged. Both verified damage cases restored the previous save.\n")
print("| Complete save | V8 | Mixed | Difference |")
print("| --- | ---: | ---: | ---: |")
for label, prefix in [("Initial", "first"), ("After rollover", "rollover")]:
    a, b = result[f"{prefix}ControlBytes"], result[f"{prefix}TrialBytes"]
    print(f"| {label} | {a:,} bytes | {b:,} bytes | {b-a:+,} bytes |")
print("\n| Workload | V8 median | Mixed median | Median pair change | Mixed faster |")
print("| --- | ---: | ---: | ---: | ---: |")
for label, prefix, count in [("Cold open", "open", 12), ("24 player histories", "reads", 12), ("Warm save", "warm", 16)]:
    a, b = result[f"{prefix}ControlSeconds"], result[f"{prefix}TrialSeconds"]
    assert len(a) == len(b) == count
    differences = [1000 * (new-old) for old, new in zip(a, b, strict=True)]
    print(f"| {label} | {1000*median(a):,.2f} ms | {1000*median(b):,.2f} ms | "
          f"{median(differences):+,.2f} ms | {sum(delta < 0 for delta in differences)}/{count} |")
print()
warm_deltas = [1000 * (new-old) for old, new in zip(result["warmControlSeconds"], result["warmTrialSeconds"], strict=True)]
blocks = [warm_deltas[i:i + 2] for i in range(0, len(warm_deltas), 2)]
rng = random.Random(444)
boots = sorted(median(value for block in rng.choices(blocks, k=len(blocks)) for value in block) for _ in range(10_000))
print(f"The warm-save interval over eight alternating blocks was [{boots[250]:+,.2f}, {boots[9750]:+,.2f}] ms.\n")
for label, prefix in [("Initial unprimed write", "first"), ("Week 2 scheduled save", "firstWeek"), ("Season rollover save", "rollover")]:
    a, b = result[f"{prefix}ControlSeconds"], result[f"{prefix}TrialSeconds"]
    print(f"- {label} was {a:.3f} s in V8 and {b:.3f} s in the mixed layout (one matched pair).")
