from collections import defaultdict
from pathlib import Path
from statistics import median
import json
import sys


rows = json.loads(Path(sys.argv[1]).read_text())
age = int(sys.argv[2])
groups = defaultdict(list)
for row in rows:
    assert row["age"] == age
    assert row["eagerQuotes"] >= row["rankedQuotes"] >= 0
    groups[row["action"]].append(row)
assert set(groups) == {"Advance week 8", "Open free agency", "Finish draft"}
count = 24 if age == 1 else 12

print(f"## Age {age} ranked trade alternatives\n")
print("| Action | Matched pairs | Thresholds | Eager quotes | Ranked quotes | "
      "Threshold ms saved | Whole action ms saved | Whole action faster |")
print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
for action, samples in groups.items():
    assert [row["number"] for row in samples] == list(range(1, count + 1))
    for field in ("decisions", "eagerQuotes", "rankedQuotes"):
        assert len({row[field] for row in samples}) == 1
    threshold = [row["eagerThresholdNS"] - row["rankedThresholdNS"] for row in samples]
    whole = [row["eagerActionNS"] - row["rankedActionNS"] for row in samples]
    first = samples[0]
    print(f"| {action} | {count} | {first['decisions']} | {first['eagerQuotes']} | {first['rankedQuotes']} | "
          f"{median(threshold)/1e6:.3f} | {median(whole)/1e6:.3f} | {sum(d > 0 for d in whole)} |")
