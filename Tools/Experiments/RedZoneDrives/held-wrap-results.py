from collections import Counter, defaultdict
import json
from pathlib import Path
from random import Random
import sys

CONTROL, TRIAL, PRIOR_CONTROL, PRIOR_TRIAL = (Path(name) for name in sys.argv[1:])
HELD = "charted contact held"

def read(path):
    rows = [json.loads(line) for line in path.read_text().splitlines()]
    assert len(rows) == 24 and all(row["report"]["games"] == 272 for row in rows)
    return {(row["seed"], row["season"]): row["report"] for row in rows}

def strip_audit(row):
    original = {name: value for name, value in row.items() if name not in ("heldWraps", "wrapTraceDiscarded")}
    original["nearGoalFirstDown"] = {
        key: {name: value for name, value in cell.items() if name != "heldFinishByDistance"}
        for key, cell in row["nearGoalFirstDown"].items()
    }
    return original

control, trial, previous_control, previous_trial = map(read, (CONTROL, TRIAL, PRIOR_CONTROL, PRIOR_TRIAL))
assert control.keys() == trial.keys() == previous_control.keys() == previous_trial.keys()
assert all(strip_audit(current) == previous_control[key] for key, current in control.items())
assert all(strip_audit(current) == previous_trial[key] for key, current in trial.items())
assert not any(item["heldWraps"] or item["wrapTraceDiscarded"] for item in control.values())
seeds = sorted({seed for seed, _ in control})
assert len(seeds) == 6 and all(sum(q == seed for q, _ in control) == 4 for seed in seeds)

def bucket(distance):
    if distance <= 3:
        return str(distance)
    if distance <= 5:
        return "4–5"
    return "6+"

def summarize(arm):
    by_seed = {seed: defaultdict(Counter) for seed in seeds}
    raw_bins = defaultdict(Counter)
    traces = defaultdict(Counter)
    skipped = Counter()
    for (seed, _), result in arm.items():
        local = by_seed[seed]
        for cell in result["nearGoalFirstDown"].values():
            held = Counter(cell["byContact"].get(HELD, {}))
            local["held total"].update(held)
            charted = Counter()
            for remaining, observed in cell["heldFinishByDistance"].items():
                distance = int(remaining)
                assert distance >= 0
                local[bucket(distance)].update(observed)
                raw_bins[distance].update(observed)
                charted.update(observed)
            local["depth known"].update(charted)
            for field in ("carries", "touchdowns", "fumbles"):
                assert held[field] >= charted[field], (field, held, charted)
            local["depth unknown"].update(held - charted)
        for name, trace in result["heldWraps"].items():
            route, remaining = name.split(" · ")
            traces[route].update(trace)
            traces[bucket(int(remaining))].update(trace)
            traces["all"].update(trace)
        skipped.update(result["wrapTraceDiscarded"])
    return by_seed, raw_bins, traces, skipped

a, a_bins, _, _ = summarize(control)
b, b_bins, routes, discarded = summarize(trial)
def pool(data, selected, label):
    out = Counter()
    for seed in selected:
        out.update(data[seed][label])
    return out

def rate(row):
    return row["touchdowns"] / row["carries"] if row["carries"] else 0

rng = Random(386)
draws = [rng.choices(seeds, k=6) for _ in range(10000)]
for label in ("held total", "depth unknown", "depth known", "0", "1", "2", "3", "4–5", "6+"):
    first, second = pool(a, seeds, label), pool(b, seeds, label)
    changes = sorted(100 * (rate(pool(b, draw, label)) - rate(pool(a, draw, label))) for draw in draws)
    print(label, dict(first), dict(second),
          round(rate(first) * 100, 3), round(rate(second) * 100, 3),
          round((rate(second)-rate(first)) * 100, 3), round(changes[250], 3), round(changes[9749], 3))

both = [distance for distance in a_bins.keys() & b_bins.keys()
        if a_bins[distance]["carries"] >= 10 and b_bins[distance]["carries"] >= 10]
coverage = [sum(group[distance]["carries"] for distance in both) for group in (a_bins, b_bins)]
print("common distance cells with ten held carries per arm", sorted(both), "coverage", coverage)
for weights in a_bins, b_bins:
    print("stable distance mix", [
        round(100*sum(weights[distance]["carries"]*rate(group[distance]) for distance in both)
              / sum(weights[distance]["carries"] for distance in both), 3)
        for group in (a_bins, b_bins)
    ])
for name, data in sorted(routes.items()):
    assert data["revisedWrapCrossesGoal"] - data["earlierWrapCrossesGoal"] == data["revisedOnly"] - data["earlierOnly"]
    assert 0 <= data["earlierDepthAndWrapCrossesGoal"] <= data["earlierDepthAndWrapSamples"] <= data["carries"]
    if name == "unmodified first wrap":
        assert data["revisedWrapCrossesGoal"] == data["actualTouchdowns"]
    print("same snap", name, dict(data))
assert 0 < routes["all"]["carries"] <= pool(b, seeds, "depth known")["carries"]
assert 0 <= routes["all"]["actualTouchdowns"] <= pool(b, seeds, "depth known")["touchdowns"]
print("discarded from same-snap accounting", dict(discarded))
