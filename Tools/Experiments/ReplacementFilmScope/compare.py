"""Summarize matched replacement film and weekly advance measurements."""

import json
from pathlib import Path
from statistics import median
import sys

results = Path(sys.argv[1])
print("| Career age | Review | Pairs | Film reads, before → after | Replacement search median change | Week advance median change |")
print("| ---: | --- | ---: | ---: | ---: | ---: |")
for age, count in ((1, 2), (30, 6)):
    for phase in ("scheduled", "injury"):
        baseline, scoped = ([json.loads((results / f"{age}-{phase}-{arm}-{n}.json").read_text())
                             for n in range(1, count + 1)] for arm in ("baseline", "scoped"))
        expected = baseline[0]
        for pairs in (baseline, scoped):
            for sample in pairs:
                assert all(sample[key] == expected[key] for key in ("year", "week", "calls"))
                assert sample["reads"] == pairs[0]["reads"] >= 0
                assert 0 < sample["replacementNS"] <= sample["advanceNS"]
        old_reads, new_reads = expected["reads"], scoped[0]["reads"]
        if phase == "scheduled":
            assert new_reads == old_reads
        elif age == 30:
            assert new_reads < old_reads
        else:
            assert new_reads <= old_reads

        def delta(key):
            return median((test[key] - control[key]) / 1_000_000 for control, test in zip(baseline, scoped))

        print(f"| {age} | {phase} | {count} | {old_reads} → {new_reads} | "
              f"{delta('replacementNS'):+.3f} ms | {delta('advanceNS'):+.3f} ms |")
