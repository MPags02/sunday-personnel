"""Compare paired official sack rates before and after the released personnel calls."""

import argparse
from pathlib import Path
from runpy import run_path
from statistics import fmean

prior = run_path(str(Path(__file__).with_name("released-474-sacks.py")))
SEEDS, AGES = prior["SEEDS"], prior["AGES"]


def estimate(pairs):
    return prior["cell"](prior["paired_estimate"](list(pairs)))


def rate(game):
    return 100 * prior["season_rates"](game)[0]


def render(old, new):
    for seed in SEEDS:
        if old[seed, 1]["opening"] != new[seed, 1]["opening"]:
            raise ValueError(f"Opening roster skill totals differ for seed {seed}")

    print("| Season | Before attempts | After attempts | Before sacks | After sacks | Before sack rate | After sack rate | Paired rate change, pp [95% interval] |")
    print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for age in AGES:
        before, after = [[arm[seed, age] for seed in SEEDS] for arm in (old, new)]
        totals = [sum(game[key] for game in rows) for key in ("passAttempts", "sacksTaken") for rows in (before, after)]
        rates = [fmean(map(rate, rows)) for rows in (before, after)]
        effects = estimate(rate(b) - rate(a) for a, b in zip(before, after))
        print(f"| {age} | " + " | ".join(f"{value:,}" for value in totals) +
              f" | {rates[0]:.3f}% | {rates[1]:.3f}% | {effects} |")

    print("\n| Time window | Before, pp | After, pp | Change in the trend, pp [95% interval] |")
    print("| --- | ---: | ---: | ---: |")
    for start, stop in ((1, 2), (1, 6)):
        opening, released = [[rate(arm[seed, stop]) - rate(arm[seed, start]) for seed in SEEDS]
                             for arm in (old, new)]
        change = estimate(b - a for a, b in zip(opening, released))
        print(f"| Seasons {start}–{stop} | {fmean(opening):+.3f} | {fmean(released):+.3f} | {change} |")

    print("\n| Sack count change per club-game | Pass volume [95% interval] | Sack rate [95% interval] |")
    print("| --- | ---: | ---: |")
    for label, pairs in (
        ("After release minus before, season one", [(old[seed, 1], new[seed, 1]) for seed in SEEDS]),
        ("After release minus before, season six", [(old[seed, 6], new[seed, 6]) for seed in SEEDS]),
        ("After release, season six minus season one", [(new[seed, 1], new[seed, 6]) for seed in SEEDS]),
    ):
        volumes, rates = zip(*(prior["exposure_split"](before, after) for before, after in pairs))
        print(f"| {label} | {estimate(volumes)} | {estimate(rates)} |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path, help="folder with the four unpacked career cohorts")
    args = parser.parse_args()
    render(prior["load"](args.artifacts, "released-474"), prior["load"](args.artifacts, "released-420"))


if __name__ == "__main__":
    main()
