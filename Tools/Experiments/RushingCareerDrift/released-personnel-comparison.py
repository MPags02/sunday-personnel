"""Compare the six-season rushing cohorts before and after the #420 release."""

import argparse
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean

HERE = Path(__file__).resolve().parent
prior = run_path(str(HERE / "compare-escape-careers.py"))
contact = run_path(str(HERE / "contact-depth.py"))
SEEDS = prior["SEEDS"]
TYPES = ("Other handoffs", "Option handoffs", "Designed keeps", "QB sneaks")
METRICS = (
    "Club rushing spread", "Bottom-quartile YPC", "Running-back YPC", "Designed-run YPC",
    "Carries per club-game", "20+ gains per 100 carries", "YPC before or without charted contact",
    "First-contact depth (yards)", "Contact depth recorded (%)",
)


def classify(season):
    rushing = season["rushing"]
    groups = [rushing[kind] for kind in TYPES]
    totals = rushing["All designed runs"]
    if any(sum(group[key] for group in groups) != totals[key] for key in ("runs", "yards")):
        raise ValueError("The four exclusive run types do not reconcile to all designed runs")
    return [(group["runs"] / totals["runs"], group["yards"] / group["runs"]) for group in groups]


def split_mix(old, new):
    before, after = classify(old), classify(new)
    mix = sum((right[0] - left[0]) * fmean((left[1], right[1])) for left, right in zip(before, after))
    yards = sum((right[1] - left[1]) * fmean((left[0], right[0])) for left, right in zip(before, after))
    delta = sum(share * ypc for share, ypc in after) - sum(share * ypc for share, ypc in before)
    if not isclose(mix + yards, delta, abs_tol=1e-12):
        raise ValueError("Run mix and within-type rate must add to the change in yards per carry")
    return mix, yards


def readings(records):
    return {key: {**prior["metrics"](row), **contact["handoff"](row)} for key, row in records.items()}


def confirm_pairing(control, released):
    for seed in SEEDS:
        if control[seed, 1]["opening"] != released[seed, 1]["opening"]:
            raise ValueError(f"Opening roster skill totals differ for seed {seed}")


def estimate(values):
    return contact["cell"](prior["paired_estimate"](list(values)))


def render(control, released):
    confirm_pairing(control, released)
    before, after = readings(control), readings(released)
    print("| Measure | Old season 1 | New season 1 | Old season 6 | New season 6 | Change in six-season trend [95% interval] |")
    print("| --- | ---: | ---: | ---: | ---: | ---: |")
    for name in METRICS:
        levels = [fmean(series[seed, age][name] for seed in SEEDS)
                  for age in (1, 6) for series in (before, after)]
        drift = estimate((after[seed, 6][name] - after[seed, 1][name])
                         - (before[seed, 6][name] - before[seed, 1][name]) for seed in SEEDS)
        print(f"| {name} | " + " | ".join(f"{value:.3f}" for value in levels) + f" | {drift} |")

    print("\n| Designed-run YPC comparison | Run mix | YPC within each run type |")
    print("| --- | ---: | ---: |")
    comparisons = (
        ("New minus old in season 1", [(control[seed, 1], released[seed, 1]) for seed in SEEDS]),
        ("New minus old in season 6", [(control[seed, 6], released[seed, 6]) for seed in SEEDS]),
        ("Old season 6 minus season 1", [(control[seed, 1], control[seed, 6]) for seed in SEEDS]),
        ("New season 6 minus season 1", [(released[seed, 1], released[seed, 6]) for seed in SEEDS]),
    )
    for label, pairings in comparisons:
        mix, yards = zip(*(split_mix(old, new) for old, new in pairings))
        print(f"| {label} | {estimate(mix)} | {estimate(yards)} |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path, help="directory holding the two arms' unpacked cohorts")
    args = parser.parse_args()
    control, released = (prior["load"](args.artifacts, arm) for arm in ("released-474", "released-420"))
    render(control, released)


if __name__ == "__main__":
    main()
