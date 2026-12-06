"""Summarize repeated draft timing trials after testing output bytes."""
import hashlib
import json
from pathlib import Path
from statistics import median
import sys


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


directory = Path(sys.argv[1])
samples = {}
for line in (directory / "trials.txt").read_text().splitlines():
    name, repeat, *values = line.split()
    picks = [float(value) for value in values]
    if not picks:
        raise ValueError(f"Missing picks for {name} trial {repeat}")
    samples.setdefault(name, []).append({
        "pickCount": len(picks), "seconds": sum(picks), "picks": picks,
        "finalCareerSHA256": digest(directory / f"{name}-{repeat}.json"),
    })
digests = {row["finalCareerSHA256"] for rows in samples.values() for row in rows}
assert len(digests) == 1, digests
assert set(samples) == {"baseline", "snapshot"}, samples
assert all(len(rows) == 4 for rows in samples.values()), samples
assert len({row["pickCount"] for rows in samples.values() for row in rows}) == 1, samples
result = {"openingCareerSHA256": digest(directory / "opening.json"), "variants": {
    name: {"medianTotalSeconds": median(row["seconds"] for row in rows), "trials": rows}
    for name, rows in samples.items()
}}
print(json.dumps(result, indent=2))
