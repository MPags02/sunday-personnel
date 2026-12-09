"""Report retained rushing ledgers from the paired published-release sack replay."""

from pathlib import Path
from runpy import run_path
from statistics import fmean
import sys

PRIMARY = (
    "Designed-run YPC",
    "Running-back YPC",
    "Club rushing spread",
    "Bottom-quartile YPC",
    "20+ gains per 100 carries",
    "Carries per club-game",
    "Points per club-game",
)
CONTACT = (
    "YPC before or without charted contact",
    "YPC from held charted contact",
    "YPC from escaped charted contact",
    "Escapes per 100 charted carries",
    "Rated power of RB carriers on designed runs",
    "Rated speed of RB carriers on designed runs",
)


def main(artifacts, original_reducer):
    original = run_path(original_reducer)
    load, metrics, estimate = (original[name] for name in ("load", "metrics", "paired_estimate"))
    seeds = original["SEEDS"]
    before, after = [load(Path(artifacts), arm) for arm in ("before-rush", "after-rush")]
    for arm in (before, after):
        assert len(arm) == 48 and sum(row["games"] for row in arm.values()) == 13_056
    for seed in seeds:
        assert before[seed, 1]["opening"] == after[seed, 1]["opening"], f"Opening roster mismatch {seed}"

    old, new = ({key: metrics(row) for key, row in arm.items()} for arm in (before, after))

    def series(arm, age, metric):
        return [arm[seed, age][metric] for seed in seeds]

    def cell(values):
        summary = estimate(values)
        low, high = summary["interval"]
        return f'{summary["mean"]:+.3f} [{low:+.3f}, {high:+.3f}]'

    print("# Running-back performance across the published rush update\n")
    print("The same eight career seeds ran for six seasons on \x607b2b0ee4\x60 and \x6088a531fe\x60. "
          "Each release has 48 complete regular seasons and 13,056 games. Opening roster skill totals "
          "match. Spread is the within-calendar standard deviation corrected for sampling variation "
          "in the previous rushing report. The intervals resample whole careers.\n")
    print("| Season | Measure | Before #572 | After #572 | Paired change [95% interval] |")
    print("| ---: | --- | ---: | ---: | ---: |")
    for age in (1, 6):
        for metric in PRIMARY:
            prior, current = series(old, age, metric), series(new, age, metric)
            change = cell([b - a for a, b in zip(prior, current)])
            print(f"| {age} | {metric} | {fmean(prior):.3f} | {fmean(current):.3f} | {change} |")
    print("\n| Year six minus year one | Before #572 | After #572 | Paired change [95% interval] |")
    print("| --- | ---: | ---: | ---: |")
    for metric in PRIMARY + CONTACT:
        a, b = ([row[seed, 6][metric] - row[seed, 1][metric] for seed in seeds] for row in (old, new))
        change = cell([current - prior for prior, current in zip(a, b)])
        print(f"| {metric} | {fmean(a):+.3f} | {fmean(b):+.3f} | {change} |")

    for arm in (old, new):
        for row in arm.values():
            parts = sum(row[key] for key in CONTACT[:3])
            assert abs(parts - row["Running-back YPC"]) < 1e-10
    print("\n| Career age | Designed-run YPC before | Designed-run YPC after | RB YPC before | RB YPC after |")
    print("| ---: | ---: | ---: | ---: | ---: |")
    for age in original["AGES"]:
        columns = [fmean(series(arm, age, label)) for label in PRIMARY[:2] for arm in (old, new)]
        print(f"| {age} | " + " | ".join(f"{value:.3f}" for value in columns) + " |")


if __name__ == "__main__":
    main(*sys.argv[1:])
