"""Summarize fifth-year option outcomes for each completed first-round draft class."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path


def totals(rows):
    counts = Counter(row["outcome"] for row in rows)
    eligible = len(rows) - counts["Unavailable"]
    exercised = counts["Exercised"]
    return {
        "drafted": len(rows),
        "eligible": eligible,
        "outcomes": dict(counts),
        "exercise_rate_all": round(exercised / len(rows), 4) if rows else None,
        "exercise_rate_eligible": round(exercised / eligible, 4) if eligible else None,
    }


def group(rows, key):
    groups = defaultdict(list)
    for row in rows:
        groups[key(row)].append(row)
    return {value: totals(items) for value, items in sorted(groups.items())}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", type=Path, nargs="+")
    args = parser.parse_args()
    classes = defaultdict(list)
    for path in args.runs:
        with path.open() as stream:
            for line in stream:
                row = json.loads(line)
                classes[row["seed"], row["draft"]].append(row)
    incomplete = {key for key, rows in classes.items() if {row["slot"] for row in rows} != set(range(1, 33))}
    complete = [row for key, rows in classes.items() if key not in incomplete for row in rows]
    print(json.dumps({
        "complete_classes": len(classes) - len(incomplete),
        "incomplete_classes": sorted(incomplete),
        "total": totals(complete),
        "by_seed": group(complete, lambda row: row["seed"]),
        "by_slot": group(complete, lambda row: row["slot"]),
        "by_position": group(complete, lambda row: row["position"]),
        "by_tier": group(complete, lambda row: row.get("tier") or "Unavailable"),
    }, indent=2))
