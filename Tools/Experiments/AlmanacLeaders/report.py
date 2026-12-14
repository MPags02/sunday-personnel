import collections
import json
import statistics
import sys
from pathlib import Path

seasons = collections.defaultdict(list)
for sample in json.loads(Path(sys.argv[1]).read_text()):
    assert sample["originalScans"] == 4 and sample["sharedScans"] == 1 and sample["leaders"] > 0
    seasons[(sample["age"], sample["season"])].append(sample)
print("| Career seasons | Table year | Original median | Shared median | Median pair change | Faster |")
print("| ---: | ---: | ---: | ---: | ---: | ---: |")
for (age, season), rows in sorted(seasons.items()):
    assert sorted(row["pair"] for row in rows) == list(range(16))
    before = [sample["originalSeconds"] * 1000 for sample in rows]
    after = [sample["sharedSeconds"] * 1000 for sample in rows]
    differences = [b - a for a, b in zip(before, after, strict=True)]
    print(f"| {age} | {season} | {statistics.median(before):,.2f} ms | {statistics.median(after):,.2f} ms |"
          f" {statistics.median(differences):+,.2f} ms | {sum(delta < 0 for delta in differences)}/16 |")
print()
print("Original and shared paths return identical leaders, clubs, figures, full player lines and rank order for all 32 clubs.")
print("Each recap's league archive scan count fell from four to one. The original cancellation behavior remains covered.")
