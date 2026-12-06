from collections import Counter, defaultdict
import json
from pathlib import Path
from random import Random
from statistics import mean
import sys

THRESHOLD = 200
AGE_LIMITS = (22, 24)
KINDS = ("pressure", "charted clean")
REGULAR_PASS_KEYS = ("attempts", "completions", "passingYards", "passingTD", "interceptions", "sacks", "sackYards")

def rows(directory):
    evidence = {}
    for path in sorted(Path(directory).rglob("*.jsonl")):
        for line in path.read_text().splitlines():
            row = json.loads(line)
            key = row["seed"], row["offset"]
            assert key not in evidence and row["games"] == 272
            evidence[key] = row
    assert len(evidence) == 54
    return evidence

def state(groups, situation, include_scrambles):
    chart = defaultdict(Counter)
    for compound, values in groups.items():
        pressure, down, read = compound.split(" · ")
        if situation != "all" and situation not in (down, read):
            continue
        stats = chart[pressure]
        stats.update(values)
        stats["dropbacks"] += values["attempts"] + values["sacks"] + (values["scrambles"] if include_scrambles else 0)
    press, clean = (chart[key] for key in KINDS)
    covered = press["dropbacks"] + clean["dropbacks"]
    if not press["dropbacks"] or not clean["dropbacks"]:
        return None
    return (press["dropbacks"] / covered, press["sacks"] / press["dropbacks"], clean["sacks"] / clean["dropbacks"],
            (press["sacks"] + clean["sacks"]) / covered)

def compare(old, new):
    p0, s0, c0, sacks0 = old
    p1, s1, c1, sacks1 = new
    exposure = (p1-p0) * ((s1+s0)-(c1+c0)) / 2
    response_under_pressure = (s1-s0) * (p1+p0) / 2
    response_clean = (c1-c0) * (2-p1-p0) / 2
    assert abs(exposure+response_under_pressure+response_clean - (sacks1-sacks0)) < 1e-10
    return tuple(100*x for x in (p0, p1, s0, s1, c0, c1, sacks0, sacks1,
                                  (sacks1-sacks0), exposure, response_under_pressure, response_clean))

METRICS = ("pressure before", "pressure after", "sack under pressure before", "sack under pressure after",
           "clean sack before", "clean sack after", "sack before", "sack after", "sack rate change",
           "exposure contribution", "pressure response contribution", "clean response contribution")

def estimate(careers, count):
    rng = Random(390)
    buckets = list(careers.values())
    aggregates = [(len(bucket), tuple(map(sum, zip(*bucket)))) for bucket in buckets]
    combined = tuple(sum(row[i] for _, row in aggregates) / count for i in range(len(METRICS)))
    draws = []
    for _ in range(6000):
        sample = rng.choices(aggregates, k=len(aggregates))
        denominator = sum(length for length, _ in sample)
        draws.append(tuple(sum(row[i] for _, row in sample) / denominator for i in range(len(METRICS))))
    for name, value, raw in zip(METRICS, combined, zip(*draws)):
        ordered = sorted(raw)
        print(name, round(value, 4), round(ordered[150], 4), round(ordered[5849], 4))

def main(baseline, film):
    reference, charted = rows(baseline), rows(film)
    assert reference.keys() == charted.keys()
    for key, observed in charted.items():
        assert reference[key] == {k: v for k, v in observed.items() if k != "dropbackFilm"}, key
        for passer in observed["passers"]:
            split = observed["dropbackFilm"].get(str(passer["id"]), {})
            assert all(passer[name] == sum(bucket[name] for bucket in split.values()) for name in REGULAR_PASS_KEYS)
    eligible = defaultdict(list)
    for (seed, offset), previous in charted.items():
        current = charted.get((seed, offset+1))
        if not current: continue
        future = {row["id"]: row for row in current["passers"] if row["attempts"] >= THRESHOLD}
        for before in previous["passers"]:
            after = future.get(before["id"])
            if before["attempts"] < THRESHOLD or not after or not AGE_LIMITS[0] <= after["age"] <= AGE_LIMITS[1]:
                continue
            assert after["age"] == before["age"]+1
            identity = str(before["id"])
            groups = previous["dropbackFilm"][identity], current["dropbackFilm"][identity]
            eligible["all qualifiers"].append((seed, *groups))
            if before["clubs"] == after["clubs"] and len(before["clubs"]) == 1 and before["openingDepth"] == after["openingDepth"] == 1:
                eligible["same club opening QB1"].append((seed, *groups))
            if not before["rookie"]:
                eligible["after a non-rookie year"].append((seed, *groups))
    assert tuple(len(eligible[group]) for group in ("all qualifiers","same club opening QB1","after a non-rookie year")) == (80,63,69)
    for cohort, pairs in eligible.items():
        for situations, include_scrambles in ((("all", "early down", "third or fourth and 7+", "deep read"), True),
                                              (("all",), False)):
            for situation in situations:
                contributions = defaultdict(list)
                for seed, before, after in pairs:
                    x, y = state(before, situation, include_scrambles), state(after, situation, include_scrambles)
                    if x is not None and y is not None: contributions[seed].append(compare(x,y))
                count = sum(map(len,contributions.values()))
                print(cohort, situation, "include scrambles",include_scrambles,"pairs",count,"eligible",len(pairs))
                estimate(contributions, count)

if __name__ == "__main__":
    main(*sys.argv[1:])
