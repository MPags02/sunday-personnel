import collections
import json
import statistics
import sys
from pathlib import Path


def read(path):
    results = collections.defaultdict(list)
    for line in Path(path).read_text().splitlines():
        row = json.loads(line)
        results[row["fixture"]].append(row)
    return results


control, candidate = map(read, sys.argv[1:])
assert set(control) == set(candidate) == {"review-731", "week2-918"}
for fixture in control:
    before, after = control[fixture], candidate[fixture]
    assert len(before) == len(after) == 5
    assert len({row["file_bytes"] for row in before + after}) == 1
    assert all(row["same_vault_bytes"] and row["same_player_pages"] for row in after)
    row = {"fixture": fixture, "paired_trials": len(before), "bytes": before[0]["file_bytes"]}
    for field in ("preview_and_install_seconds", "first_save_seconds", "cached_save_seconds"):
        row[field] = {
            "control": round(statistics.median(item[field] for item in before), 4),
            "candidate": round(statistics.median(item[field] for item in after), 4),
            "candidate_minus_control": round(statistics.median(b[field] - a[field] for a, b in zip(before, after)), 4),
        }
    print(json.dumps(row, sort_keys=True))
