from collections import Counter
import json
from pathlib import Path
import sys


def rows(path):
    result = {}
    for line in path.read_text().splitlines():
        row = json.loads(line)
        key = (row["career"], row["fixture"])
        if key in result:
            raise ValueError(f"Duplicate game {key} in {path}")
        result[key] = row
    return result


def summarize(evidence, destination):
    filed = json.loads((evidence / "short-catch-fixtures.json").read_text())
    baseline = rows(destination / "baseline.jsonl")
    repeat = rows(destination / "repeat.jsonl")
    candidate = rows(destination / "candidate.jsonl")
    if len(baseline) != 544 or len(repeat) != 272 or baseline.keys() != candidate.keys():
        raise ValueError("Incomplete or unpaired games")
    if repeat != {key: row for key, row in baseline.items() if key[0] == 39067}:
        raise ValueError("Baseline failed to reproduce")

    expected = Counter((finding["career"], finding["fixture"]) for finding in filed["missedCredits"])
    if not expected or not expected.keys() <= baseline.keys():
        raise ValueError("Missing expected scoring changes")
    totals = Counter()
    for key, original in baseline.items():
        current = candidate[key]
        predicted = expected[key]
        if current != {
            **original,
            "receiverDrops": original["receiverDrops"] - predicted,
            "breakups": original["breakups"] + predicted,
            "creditedIncompletions": original["creditedIncompletions"] + predicted,
        }:
            raise ValueError(f"Unexpected tape or stat change in {key}")
        totals.update({field: original[field] for field in ("snaps", "incompletions", "receiverDrops", "breakups", "creditedIncompletions")})

    count = expected.total()
    positions = Counter(finding["trace"]["position"] for finding in filed["missedCredits"])
    print("# Short contested-catch scoring")
    print()
    print(f"Paired {len(baseline)} games and {totals['snaps']:,} snaps. The {len(repeat)}-game baseline repeat matched.")
    print(f"The same {totals['incompletions']:,} incompletions were recorded in both arms.")
    print(f"Reassigned {count} drops to the marker who contested the catch in {len(expected)} games.")
    print(f"Credits by position: {', '.join(f'{role} {n}' for role, n in sorted(positions.items()))}.")
    print(f"Official breakups: {totals['breakups']:,} → {totals['breakups'] + count:,}.")
    print(f"Receiver drops: {totals['receiverDrops']:,} → {totals['receiverDrops'] - count:,}.")
    print(f"The other {filed['shortIndependentDrops']} short independent drops and {filed['shortContestWithoutReach']} "
          "short contest failures without a defender in reach retained their original scoring.")


if __name__ == "__main__":
    summarize(Path(sys.argv[1]), Path(sys.argv[2]))
