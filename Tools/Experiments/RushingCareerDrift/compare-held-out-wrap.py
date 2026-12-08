"""Compare both first-wrap strengths against the released game on new calendars."""

import json
from pathlib import Path
from runpy import run_path
import sys

FOLDER = Path(__file__).resolve().parent
PLAN = json.loads((FOLDER / "held-out-wrap.json").read_text())
COHORTS = {name: tuple(seeds) for name, seeds in PLAN["cohorts"].items()}
SEEDS = tuple(seed for seeds in COHORTS.values() for seed in seeds)
RELEASED = "released-474"
FULL = "escape-trial"
HALF = "half-relief"
LABELS = {RELEASED: "Released", FULL: "Full relief", HALF: "Half relief"}
STUDY = run_path(str(FOLDER / "compare-low-power-wrap.py"))
CAREERS = STUDY["source"]
TRANSFERS = STUDY["moves"]

assert len(set(SEEDS)) == len(SEEDS) == 8
assert set(SEEDS).isdisjoint(CAREERS.SEEDS)
CAREERS.SEEDS = SEEDS
CAREERS.COHORTS = COHORTS
TRANSFERS.COHORTS = COHORTS


def unpack(downloads, root, arm):
    for cohort in COHORTS:
        path = downloads / f"lead-back-{arm}-{cohort}.tar.gz"
        STUDY["unpack_bundle"](path.read_bytes(), root / f"career-trends-{arm}-{cohort}", cohort)


def print_scoring(comparisons):
    print("| Age | Released points per club-game | Full relief change | Half relief change |")
    print("| ---: | ---: | ---: | ---: |")
    for age in CAREERS.AGES:
        full = comparisons[FULL]["seasonEffects"][age]["Points per club-game"]
        half = comparisons.get(HALF)
        reduced = half["seasonEffects"][age]["Points per club-game"] if half is not None else None
        change = TRANSFERS.fmt(reduced["mean"], reduced["interval"]) if reduced is not None else "Unavailable"
        print(f"| {age} | {full['control']:.3f} | {TRANSFERS.fmt(full['mean'], full['interval'])} | {change} |")
    print()


def print_rushing(comparisons):
    print("| Age | Metric | Released | Full relief change | Half relief change |")
    print("| ---: | --- | ---: | ---: | ---: |")
    for age in (1, 6):
        for metric in ("Club rushing spread", "Bottom-quartile YPC", "Running-back YPC", "20+ gains per 100 carries",
                       "Fumbles per 100 carries"):
            full = comparisons[FULL]["seasonEffects"][age][metric]
            half = comparisons.get(HALF)
            reduced = half["seasonEffects"][age][metric] if half is not None else None
            change = TRANSFERS.fmt(reduced["mean"], reduced["interval"]) if reduced is not None else "Unavailable"
            print(f"| {age} | {metric} | {full['control']:.3f} | {TRANSFERS.fmt(full['mean'], full['interval'])} | {change} |")
    print()


def print_transfers(root, arms):
    print("| Minimum carries | Relief | Released transfers and slope | Trial transfers and slope | Paired slope change |")
    print("| ---: | --- | ---: | ---: | ---: |")
    for minimum in (80, 100, 150):
        original = STUDY["transfers"](root, RELEASED, minimum)
        left = STUDY["slope_by_seed"](original, SEEDS)
        assert left is not None
        for arm in arms[1:]:
            selected = STUDY["transfers"](root, arm, minimum)
            right = STUDY["slope_by_seed"](selected, SEEDS)
            assert right is not None
            intervals = STUDY["differences"](original, selected)
            print(f"| {minimum} | {LABELS[arm]} | {sum(map(len, original.values()))}, {left:+.3f} | "
                  f"{sum(map(len, selected.values()))}, {right:+.3f} | {TRANSFERS.fmt(right-left, intervals)} |")
    print()


def report(downloads, root, half_status):
    assert half_status in ("success", "failure", "skipped", "cancelled")
    arms = (RELEASED, FULL, HALF) if half_status == "success" else (RELEASED, FULL)
    for arm in arms:
        unpack(downloads, root, arm)
    original = CAREERS.load(root, RELEASED)
    comparisons = {arm: CAREERS.report(original, CAREERS.load(root, arm)) for arm in arms[1:]}
    assert all(result["gameCountPerEngine"] == 13_056 for result in comparisons.values())
    print("# Held-out below-neutral running-back first-wrap comparison\n")
    print("Each engine ran eight new six-season careers, with 13,056 regular-season games and matched initial "
          "roster skill totals. The careers were resampled as units for the 95% intervals. "
          "Full relief restores half of the strength below 70 on the first fitted or climbing wrap. "
          "The sensitivity uses one quarter of that deficit.\n")
    print("Held-out seeds: " + ", ".join(map(str, SEEDS)) + ".\n")
    if HALF not in arms:
        print(f"The half-relief verification did not complete ({half_status}). The full comparison is shown "
              "using the matched released controls.\n")
    print_scoring(comparisons)
    print_rushing(comparisons)
    print_transfers(root, arms)


if __name__ == "__main__":
    command = sys.argv[1]
    if command == "plan":
        which, cohort = sys.argv[2:4]
        print(PLAN["revisions"][which], *COHORTS[cohort])
    elif command == "check":
        cohort, regular, players = sys.argv[2:5]
        TRANSFERS.validate(Path(regular), Path(players), cohort)
    elif command == "report":
        downloaded, work, half_status = sys.argv[2:5]
        report(Path(downloaded), Path(work), half_status)
    else:
        raise ValueError(f"Unknown study command {command}")
