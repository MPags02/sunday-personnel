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


def read_classes(paths):
    classes = defaultdict(dict)
    for path in paths:
        with path.open() as stream:
            for line_number, line in enumerate(stream, start=1):
                row = json.loads(line)
                key = row["seed"], row["draft"]
                slot = row["slot"]
                if type(slot) is not int or slot not in range(1, 33):
                    raise ValueError(f"{path}:{line_number}: invalid first-round slot {slot}")
                if slot in classes[key]:
                    raise ValueError(f"{path}:{line_number}: duplicate pick {slot} in seed {key[0]}, draft {key[1]}")
                classes[key][slot] = row
    return classes


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", type=Path, nargs="+")
    args = parser.parse_args()
    try:
        classes = read_classes(args.runs)
    except ValueError as error:
        parser.error(str(error))
    incomplete = {key for key, rows in classes.items() if len(rows) != 32}
    complete = [row for key, rows in classes.items() if key not in incomplete for row in rows.values()]
    print(json.dumps({
        "complete_classes": len(classes) - len(incomplete),
        "incomplete_classes": sorted(incomplete),
        "total": totals(complete),
        "by_seed": group(complete, lambda row: row["seed"]),
        "by_slot": group(complete, lambda row: row["slot"]),
        "by_position": group(complete, lambda row: row["position"]),
        "by_tier": group(complete, lambda row: row.get("tier") or "Unavailable"),
    }, indent=2))
