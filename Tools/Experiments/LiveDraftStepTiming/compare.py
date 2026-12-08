"""Compare actual saved rival picks on the same complete drafts."""

import json
from pathlib import Path
import re
from statistics import median
import sys

directory = Path(sys.argv[1])
print("# Saved picks in the live iPhone draft")
print()
print("Both arms advance the same saved draft one pick at a time and save each result.")
print()
print("| Career age | Pairs | Timed rival picks per draft | Measure | Cold median | Cached median | Paired change |")
print("| ---: | ---: | ---: | --- | ---: | ---: | ---: |")
for age in (1, 30):
    samples = {
        arm: [json.loads((directory / f"{age}-{arm}-{pair}.json").read_text()) for pair in (1, 2)]
        for arm in ("cold", "cached")
    }
    reference = samples["cold"][0]
    pick_keys = ("slot", "owner", "selected", "rival", "final")
    def order(sample):
        return [tuple(pick[key] for key in pick_keys) for pick in sample["picks"]]
    assert len(reference["picks"]) > 150
    assert [p["slot"] for p in reference["picks"]] == list(range(1, len(reference["picks"]) + 1))
    assert [p["final"] for p in reference["picks"]] == [False] * (len(reference["picks"]) - 1) + [True]
    for key in ("checkpoint", "final"):
        assert re.fullmatch("[0-9a-f]{64}", reference[key])
    for arm, pairs in samples.items():
        for sample in pairs:
            assert sample["age"] == age and sample["arm"] == arm and order(sample) == order(reference)
            assert all(reference[key] == sample[key] for key in ("checkpoint", "final"))
            assert all(type(pick[key]) is int and pick[key] > 0
                       for pick in sample["picks"] for key in ("simulationNS", "saveNS"))
    count = sum(p["rival"] and not p["final"] for p in reference["picks"])
    assert count > 100
    for label, keys in (
        ("Engine only", ("simulationNS",)),
        ("Career save", ("saveNS",)),
        ("Engine and save", ("simulationNS", "saveNS")),
    ):
        def per_pick(sample):
            return [sum(p[k] for k in keys)/1e6 for p in sample["picks"] if p["rival"] and not p["final"]]
        cold, cached = (list(map(per_pick, group)) for group in samples.values())
        differences = [b-a for pair_a,pair_b in zip(cold,cached) for a,b in zip(pair_a,pair_b)]
        print(f"| {age} | 2 | {count} | {label} | {median(sum(cold, [])):.2f} ms | "
              f"{median(sum(cached, [])):.2f} ms | {median(differences):+.2f} ms |")
print()
print("The final selection still plays training camp and is included in the exact career checks. The table measures ordinary rival picks.")
