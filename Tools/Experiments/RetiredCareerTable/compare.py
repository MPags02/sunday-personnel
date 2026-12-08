"""Report exact paired retired-career rows and paired Apple Silicon timings."""

import json
import math
from pathlib import Path
from statistics import median
import sys

root = Path(sys.argv[1])
print("# Opening the Retired players table on Apple Silicon\n")
print("Every paired process reopened the same career and matched every displayed row against the prior full-season reader.")
print("Half of the pairs ran the full-season reader first. Half ran the table-field reader first.\n")
print("| Completed seasons | Retired players | Saved rolls | Full-season median | Table-field median | Paired change | Faster pairs |")
print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
for age in (1, 30):
    records = [json.loads((root / f"{age}-{pair}.json").read_text()) for pair in (1, 2, 3, 4)]
    assert [row["first"] for row in records] == ["full", "fields", "full", "fields"]
    assert all(row["age"] == age and row["rows"] == records[0]["rows"] > 0
               and row["recordedRolls"] == records[0]["recordedRolls"] > 0 for row in records)
    prior, review = ([row[field] * 1000 for row in records] for field in ("fullSeconds", "fieldsSeconds"))
    assert all(math.isfinite(value) and value > 0 for value in prior + review)
    differences = [new - old for old, new in zip(prior, review)]
    print(f"| {age} | {records[0]['rows']:,} | {records[0]['recordedRolls']} | "
          f"{median(prior):.2f} ms | {median(review):.2f} ms | {median(differences):+.2f} ms | "
          f"{sum(delta < 0 for delta in differences)}/{len(differences)} |")
