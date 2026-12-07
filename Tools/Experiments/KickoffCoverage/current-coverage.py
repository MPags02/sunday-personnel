import json
from pathlib import Path
import sys

directory = Path(sys.argv[1])
cohorts = {"matched": {41301, 41319, 41327}, "heldout": {51301, 51319, 51327}}
for name, seeds in cohorts.items():
    print(f"## {name}\n")
    print("| Lineup | Returns | Back on coverage | Multiple backs | WR slots | TE slots | Credited yards/return | Unflagged 40+ | Accepted fouls |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for arm in ("control", "candidate"):
        rows = [json.loads(line) for line in (directory / f"{arm}-{name}.jsonl").read_text().splitlines()]
        assert {row["seed"] for row in rows} == seeds and sum(row["games"] for row in rows) == 480
        eligible = sum(row["returns"] for row in rows)
        absent = sum(row["backsPerReturn"].get("0", 0) for row in rows)
        multiple = sum(count for row in rows for backs, count in row["backsPerReturn"].items() if int(backs) >= 2)
        gained = sum(row["yards"] for row in rows)
        unflagged = sum(row["unflaggedReturns"] for row in rows)
        long = sum(row["unflaggedAtLeast40Yards"] for row in rows)
        flags = sum(sum(row["acceptedFouls"].values()) for row in rows)
        assert flags + unflagged == eligible and unflagged > 0
        receivers, tight_ends = (sum(row["positionCounts"].get(position, 0) for row in rows) for position in ("WR", "TE"))
        print(f"| {arm} | {eligible} | {1 - absent / eligible:.1%} | {multiple / eligible:.1%} | "
              f"{receivers / eligible:.2f} | {tight_ends / eligible:.2f} | {gained / eligible:.2f} | "
              f"{long / unflagged:.2%} | {flags} |")
    print()
