"""Verify matched Apple trials and summarize their paired deltas."""
from pathlib import Path
from statistics import median
import json
import sys

folder = Path(sys.argv[1])
trials = {}
for file in sorted(folder.glob("*.json")):
    result = json.loads(file.read_text())
    key = result["age"], result["repetition"], result["arm"]
    assert key not in trials, key
    trials[key] = result

arms = ("control", "candidate")
ages = (1, 30)
repetitions = (1, 2, 3)
assert set(trials) == {
    (age, repetition, arm) for age in ages for repetition in repetitions for arm in arms
}
metrics = (
    ("Save bytes", lambda row: row["saveBytes"]),
    ("Live payload bytes", lambda row: row["liveBytes"]),
    ("Reopen ms", lambda row: 1000 * row["load"]["seconds"]),
    ("Reopen peak MiB", lambda row: row["load"]["peakBytes"] / 1024**2),
    ("Reopen retained MiB", lambda row: row["load"]["lastBytes"] / 1024**2),
    ("Warm save ms", lambda row: 1000 * row["warmSave"]["seconds"]),
    ("Warm save peak MiB", lambda row: row["warmSave"]["peakBytes"] / 1024**2),
)
print("Three paired repetitions per season on Apple Silicon")
print()
print("| Season | Metric | Inline median | Paged median | Median paired change |")
print("| ---: | --- | ---: | ---: | ---: |")
for age in ages:
    pairs = [tuple(trials[age, repetition, arm] for arm in arms) for repetition in repetitions]
    for control, candidate in pairs:
        assert control["version"] <= 11 and control["archivedCount"] == 0
        assert control["priorHash"] == control["backupHash"]
        assert candidate["priorHash"] == candidate["backupHash"]
        assert control["careerHash"] == candidate["careerHash"]
        assert control["signingCount"] == candidate["signingCount"]
        assert all(row[action]["samples"] >= 2 for row in (control, candidate) for action in ("load", "warmSave"))
        if age == 30:
            assert candidate["version"] == 12
            assert 0 < candidate["archivedCount"] < candidate["signingCount"]
    assert len({candidate["archivedCount"] for _, candidate in pairs}) == 1
    for caption, extract in metrics:
        left = [extract(control) for control, _ in pairs]
        right = [extract(candidate) for _, candidate in pairs]
        paired = [candidate - control for control, candidate in zip(left, right)]
        print(f"| {age} | {caption} | {median(left):,.2f} | {median(right):,.2f} | {median(paired):+,.2f} |")
    sample = pairs[0][1]
    print(f"| {age} | Reports in archive | 0 | {sample['archivedCount']:,} of {sample['signingCount']:,} | |")
