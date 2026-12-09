"""Partition changed season-leading passing and receiving yards by target mix."""

from collections import defaultdict
import json
import math
from pathlib import Path
from statistics import fmean
import sys

SEEDS = (64511, 64512, 64513, 64514)
ZERO = dict(opportunities=0, catches=0, yards=0)


def load(root):
    by_key = {}
    for seed in SEEDS:
        rows = (root / f"current-{seed}.jsonl").read_text().splitlines()
        if len(rows) != 16:
            raise ValueError(f"Expected sixteen seasons for {seed}")
        for age, line in enumerate(rows):
            season = json.loads(line)
            if (season["seed"], season["offset"], season["games"]) != (seed, age, 272):
                raise ValueError(f"Unexpected calendar season for {seed}")
            by_key[seed, age] = season
    return by_key


def paired_rates(before_units, before_count, after_units, after_count):
    before = before_units / before_count if before_count else None
    after = after_units / after_count if after_count else None
    if before is None:
        before = after if after is not None else 0
    return before, before if after is None else after


def components(before, after, dimension):
    old, new = (item["total"] for item in (before, after))
    splits = before[dimension], after[dimension]
    for total, split in zip((old, new), splits):
        for metric in ZERO:
            if sum(row[metric] for row in split.values()) != total[metric]:
                raise ValueError(f"Unreconciled {dimension} {metric}")
    old_count, new_count = old["opportunities"], new["opportunities"]
    mean_count = (old_count + new_count) / 2
    own_ypa, other_ypa = old["yards"] / old_count, new["yards"] / new_count
    volume = (new_count - old_count) * (own_ypa + other_ypa) / 2
    results = {}
    for bucket in sorted(splits[0].keys() | splits[1].keys()):
        a, b = (s.get(bucket, ZERO) for s in splits)
        p, q = a["opportunities"] / old_count, b["opportunities"] / new_count
        c, d = paired_rates(a["catches"], a["opportunities"], b["catches"], b["opportunities"])
        y, z = paired_rates(a["yards"], a["catches"], b["yards"], b["catches"])
        mix = mean_count * (q - p) * (c * y + d * z) / 2
        caught = mean_count * (p + q) / 2 * (d - c) * (y + z) / 2
        yards_per_catch = mean_count * (p + q) / 2 * (z - y) * (c + d) / 2
        results[bucket] = (mix, caught, yards_per_catch)
    yards = sum(map(sum, results.values()))
    if not math.isclose(yards, mean_count * (other_ypa - own_ypa), rel_tol=0, abs_tol=1e-8):
        raise ValueError(f"Paired {dimension} efficiency does not reconcile")
    if not math.isclose(yards + volume, new["yards"] - old["yards"], rel_tol=0, abs_tol=1e-8):
        raise ValueError(f"Paired {dimension} yards do not reconcile")
    return volume, results


def table(first, second, category, dimension):
    by_bucket = defaultdict(list)
    volumes = []
    for key, year in first.items():
        before, after = (arm["leaders"][category]["profile"] for arm in (year, second[key]))
        volume, groups = components(before, after, dimension)
        volumes.append(volume)
        for bucket, row in groups.items():
            by_bucket[bucket].append(row)

    print(f"### {category}, {dimension}\n")
    print("| Bucket | Target mix | Completion rate within bucket | Yards per catch within bucket | Total efficiency |")
    print("| --- | ---: | ---: | ---: | ---: |")
    totals = [0.0, 0.0, 0.0]
    for bucket in sorted(by_bucket):
        averages = [sum(values) / len(first) for values in zip(*by_bucket[bucket])]
        totals = [old + new for old, new in zip(totals, averages)]
        print(f"| {bucket} | " + " | ".join(f"{n:+.2f}" for n in (*averages, sum(averages))) + " |")
    print("| Total | " + " | ".join(f"{n:+.2f}" for n in (*totals, sum(totals))) + " |")
    print()
    print(f"Mean opportunity contribution {fmean(volumes):+.2f} yards. Total mean change "
          f"{sum(totals) + fmean(volumes):+.2f} yards.\n")


def depth_share(ledger, category):
    profiles = [season["passing"] if category == "League passing" else season["leaders"][category]["profile"]
                for season in ledger.values()]
    attempts = sum(profile["total"]["opportunities"] for profile in profiles)
    downfield = sum(profile["byDepth"].get(bucket, ZERO)["opportunities"]
                    for profile in profiles for bucket in ("10–19", "20+"))
    return downfield / attempts


def report(first, second):
    print("| Attempts or targets at least 10 air yards | Before | After |")
    print("| --- | ---: | ---: |")
    for category in ("League passing", "passingYards", "receivingYards"):
        print(f"| {category} | {depth_share(first, category):.1%} | {depth_share(second, category):.1%} |")
    print()
    for category in ("passingYards", "receivingYards"):
        for dimension in ("byDepth", "byConcept"):
            table(first, second, category, dimension)


if __name__ == "__main__":
    report(*(load(Path(directory)) for directory in sys.argv[1:]))
