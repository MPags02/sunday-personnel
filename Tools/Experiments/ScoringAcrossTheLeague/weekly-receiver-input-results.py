from math import comb
from collections import defaultdict
import json
from pathlib import Path
from random import Random
from statistics import mean
import sys

FACTORS = (("membership", 16), ("ratings", 64), ("health", 128), ("depth order", 256))
WR = sum(bit for _, bit in FACTORS)
NON_SKILL = 1 | 4 | 8
OTHER_SKILL = 2 | 32
MASK_COUNT = 512

def subsets(bits):
    return [mask for mask in range(MASK_COUNT) if not mask & ~bits]

BACKGROUNDS = [(outer | inner, 1 / (4 * comb(3, outer.bit_count()) * 3 * comb(2, inner.bit_count())))
               for outer in subsets(NON_SKILL) for inner in subsets(OTHER_SKILL)]
TERMS = {
    label: [(background | mask, background | mask | bit, weight / (4 * comb(3, mask.bit_count())))
            for background, weight in BACKGROUNDS for mask in subsets(WR & ~bit)]
    for label, bit in FACTORS
}
TERMS["all receivers"] = [(background, background | WR, weight) for background, weight in BACKGROUNDS]
assert abs(sum(weight for _, weight in BACKGROUNDS) - 1) < 1e-12

def effects(values):
    result = {label: sum((values[after] - values[before]) * weight for before, after, weight in terms)
              for label, terms in TERMS.items()}
    assert abs(result["all receivers"] - sum(result[label] for label, _ in FACTORS)) < 1e-8
    return result

def sample(path, engine):
    with (Path(path) / f"{engine}.json").open() as stream:
        rows = json.load(stream)
    assert len(rows) == 4 and all(row["engine"] == engine for row in rows)
    return {row["selection"]["seed"]: row for row in rows}

def measurements(game):
    flow = game["result"]["team"]["flow"]
    points = game["result"]["team"]["points"]
    receivers = game["receivers"]
    return (
        points, 100 * (points < 12),
        (flow["touchdowns"], 1), (flow["redZonePossessions"], 1),
        (100 * game["pressuredDropbacks"], game["dropbacks"]), (100 * game["sacks"], game["dropbacks"]),
        (100 * receivers["firstReads"], game["dropbacks"]), (100 * receivers["targets"], game["dropbacks"]),
        (100 * receivers["openTargets"], receivers["chartedTargets"]),
        (100 * receivers["pressuredTargets"], receivers["targets"]),
        (receivers["yards"], 1), (receivers["healthy"], 1), (receivers["topThreeHealthyGradeSum"], 1),
    )

def fixtures(old, new, anchor):
    recorded = {arm["mask"]: arm for arm in old["arms"] if arm["anchor"] == anchor}
    observed = {arm["mask"]: arm for arm in new["arms"] if arm["anchor"] == anchor}
    assert set(recorded) == set(range(64)) and set(observed) == set(range(MASK_COUNT))
    for mask, previous in recorded.items():
        expanded = (mask & ~16) | (WR if mask & 16 else 0)
        current = observed[expanded]
        assert previous["omittedFixtures"] == current["omittedFixtures"]
        without_receiver_usage = [{k: v for k, v in game.items() if k != "receivers"} for game in current["games"]]
        assert previous["games"] == without_receiver_usage, (new["selection"]["name"], anchor, mask)
    by_arm = []
    for mask in range(MASK_COUNT):
        arm = observed[mask]
        games = {g["result"]["id"]: g for g in arm["games"]}
        assert len(games) == len(arm["games"])
        assert len(games) + len(set(arm["omittedFixtures"])) == 17
        by_arm.append(games)
    common = sorted(set.intersection(*(set(games) for games in by_arm)))
    previous_common = set.intersection(*(set(g["result"]["id"] for g in arm["games"]) for arm in recorded.values()))
    assert set(common) <= previous_common
    print(new["selection"]["name"], "shared fixtures", len(common), "earlier arm intersection", len(previous_common))
    return [[measurements(arm[fixture]) for arm in by_arm] for fixture in common]

def analyze(engine, anchor, previous, current):
    print("Engine", engine, "opponent and draw", anchor)
    assert previous.keys() == current.keys()
    grouped = []
    for seed in sorted(previous):
        assert previous[seed]["selection"] == current[seed]["selection"]
        grouped.append(fixtures(previous[seed], current[seed], anchor))
    rows = [row for team in grouped for row in team]
    random = Random(123)
    draws = [[(team, index) for team, data in enumerate(grouped)
              for index in random.choices(range(len(data)), k=len(data))] for _ in range(6000)]
    for index, name in enumerate(("points per club-game", "games below 12 points (%)")):
        contributions = [[effects([item[index] for item in row]) for row in team] for team in grouped]
        result = effects([mean(row[mask][index] for row in rows) for mask in range(MASK_COUNT)])
        for label, effect in result.items():
            replicates = sorted(mean(contributions[team][slot][label] for team, slot in draw) for draw in draws)
            direct = mean(item[label] for team in contributions for item in team)
            assert abs(direct-effect) < 1e-8
            print(name, label, round(effect, 3), round(replicates[150], 3), round(replicates[5849], 3))
    names = ("offensive TD/game", "red-zone trips/game", "pressure %", "sacks %",
             "receiver first reads/dropback %", "receiver targets/dropback %", "receiver open/charted %",
             "receiver pressured targets %", "receiving yards/game", "healthy receivers", "first three healthy WR grade sum")
    for index, label in enumerate(names, start=2):
        values = []
        for mask in range(MASK_COUNT):
            count, total = map(sum, zip(*(row[mask][index] for row in rows)))
            assert total
            values.append(count / total)
        print(label, "all later/all earlier support", round(values[0], 3), round(values[-1], 3),
              {name: round(change, 3) for name, change in effects(values).items()})

if __name__ == "__main__":
    prior, trial = sys.argv[1:]
    for engine in ("earlier", "latest"):
        old, new = sample(prior, engine), sample(trial, engine)
        for anchor in ("earlier", "latest"):
            analyze(engine, anchor, old, new)
