"""Summarize paired Apple Silicon final-draft action timings."""
import json
from pathlib import Path
from statistics import median
import sys

folder = Path(sys.argv[1])
print("# Repeated player prices in rival trade assessments")
print()
print("Each pair starts from the same draft or Week 9 checkpoint. Both paths require identical settled careers.")
print()
print("| Completed seasons | Action | Pairs | Baseline median | Review median | Paired median review change | Review faster |")
print("| ---: | --- | ---: | ---: | ---: | ---: | ---: |")


def read_trial(age, arm, pair):
    data = json.loads((folder / f"{age}-{arm}-{pair}.json").read_text())
    turns = data["turns"]
    assert data["picks"] and len(set(data["picks"])) == len(data["picks"])
    assert turns and all(isinstance(turn["elapsed"], int) and turn["elapsed"] > 0 for turn in turns)
    assert [turn["final"] for turn in turns] == [False] * (len(turns) - 1) + [True]
    assert all(not turn["phases"] for turn in turns)
    slots = [turn["slot"] for turn in turns]
    assert slots == sorted(set(slots))
    return data["picks"], slots, turns[-1]["elapsed"], sum(turn["elapsed"] for turn in turns)


for age, count in ((1, 4), (30, 6)):
    baseline = [read_trial(age, "baseline", pair) for pair in range(1, count + 1)]
    review = [read_trial(age, "review", pair) for pair in range(1, count + 1)]
    assert all(trial[:2] == baseline[0][:2] for trial in baseline + review)
    for index, action in ((2, "Final GM action"), (3, "All GM actions")):
        earlier = [trial[index] / 1_000_000 for trial in baseline]
        later = [trial[index] / 1_000_000 for trial in review]
        changes = [right - left for left, right in zip(earlier, later)]
        print(f"| {age} | {action} | {count} | {median(earlier):.3f} ms | {median(later):.3f} ms | "
              f"{median(changes):+.3f} ms | {sum(change < 0 for change in changes)} |")
    desk = {
        arm: [json.loads((folder / f"{age}-desk-{arm}-{pair}.json").read_text()) for pair in range(1, count + 1)]
        for arm in ("baseline", "review")
    }
    trials = desk["baseline"] + desk["review"]
    assert all(type(item["elapsed"]) is int and item["elapsed"] > 0 for item in trials)
    moved = trials[0]["playersMoved"]
    assert type(moved) is int and moved >= 0 and all(item["playersMoved"] == moved for item in trials)
    earlier = [trial["elapsed"] / 1_000_000 for trial in desk["baseline"]]
    later = [trial["elapsed"] / 1_000_000 for trial in desk["review"]]
    changes = [right - left for left, right in zip(earlier, later)]
    print(f"| {age} | Week 9 rival trade desks ({moved} players moved) | {count} | {median(earlier):.3f} ms | "
          f"{median(later):.3f} ms | {median(changes):+.3f} ms | {sum(change < 0 for change in changes)} |")
print()
print("All checkpoints come from the same generated career. Draft times cover the complete action.")
