"""Measure the broader rushing outcomes of the queued goal-line reviews."""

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
    before, after = [load(Path(artifacts), arm) for arm in ("published", "queued")]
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

    print("# Rushing across six seasons with the queued goal-line reviews\n")
    print("The same eight career seeds ran on published rush 88a531fe and the verified queue "
          "projection 68a229ba. The published gameplay matches the Settings base. Each engine "
          "covers 48 regular seasons and 13,056 games. Opening roster skill totals match. "
          "The trial contains the queued fourth-and-goal and both short-field rushing changes. "
          "The spread is the within-calendar standard deviation corrected for sampling variation. "
          "The intervals resample whole careers.\n")
    print("| Season | Measure | Published | Queued goal-line reviews | Paired change [95% interval] |")
    print("| ---: | --- | ---: | ---: | ---: |")
    for age in (1, 6):
        for metric in PRIMARY:
            prior, current = series(old, age, metric), series(new, age, metric)
            change = cell([b - a for a, b in zip(prior, current)])
            print(f"| {age} | {metric} | {fmean(prior):.3f} | {fmean(current):.3f} | {change} |")
    print("\n| Year six minus year one | Published | Queued goal-line reviews | Paired change [95% interval] |")
    print("| --- | ---: | ---: | ---: |")
    for metric in PRIMARY + CONTACT:
        a, b = ([row[seed, 6][metric] - row[seed, 1][metric] for seed in seeds] for row in (old, new))
        change = cell([current - prior for prior, current in zip(a, b)])
        print(f"| {metric} | {fmean(a):+.3f} | {fmean(b):+.3f} | {change} |")

    print("\n| Season | Careers with higher bottom-quartile YPC | Careers with narrower club spread |")
    print("| ---: | ---: | ---: |")
    for age in original["AGES"]:
        bottom = sum(new[seed, age]["Bottom-quartile YPC"] > old[seed, age]["Bottom-quartile YPC"]
                     for seed in seeds)
        spread = sum(new[seed, age]["Club rushing spread"] < old[seed, age]["Club rushing spread"]
                     for seed in seeds)
        print(f"| {age} | {bottom} / {len(seeds)} | {spread} / {len(seeds)} |")

    for arm in (old, new):
        for row in arm.values():
            parts = sum(row[key] for key in CONTACT[:3])
            assert abs(parts - row["Running-back YPC"]) < 1e-10
    print("\n| Career age | Published designed-run YPC | Queued designed-run YPC | Published RB YPC | Queued RB YPC |")
    print("| ---: | ---: | ---: | ---: | ---: |")
    for age in original["AGES"]:
        columns = [fmean(series(arm, age, label)) for label in PRIMARY[:2] for arm in (old, new)]
        print(f"| {age} | " + " | ".join(f"{value:.3f}" for value in columns) + " |")


if __name__ == "__main__":
    main(*sys.argv[1:])
