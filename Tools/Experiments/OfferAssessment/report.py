import json
import statistics
import sys
from pathlib import Path

scratch = Path(sys.argv[1])
by_version = {}
for version in ("base", "review"):
    result = {}
    for pair in (1, 2):
        path = scratch / f"{version}-{pair}" / "timings.json"
        for row in json.loads(path.read_text()):
            result.setdefault(row["action"], []).extend(row["nanoseconds"])
    by_version[version] = result

print("| Action | Original median | Prepared median | Change |")
print("| --- | ---: | ---: | ---: |")
before, after = by_version["base"], by_version["review"]
assert list(before) == list(after)
for action in before:
    old, new = (statistics.median(values[action]) / 1e6 for values in (before, after))
    print(f"| {action} | {old:,.2f} ms | {new:,.2f} ms | {(new/old-1):+.1%} |")

totals = []
for version in (before, after):
    rounds = [times for action, times in version.items() if action.startswith("Bidding round ")]
    assert len(rounds) == 6
    totals.append(statistics.median(map(sum, zip(*rounds, strict=True))) / 1e6)
print(f"| Six bidding rounds | {totals[0]:,.2f} ms | {totals[1]:,.2f} ms | {(totals[1]/totals[0]-1):+.1%} |")
