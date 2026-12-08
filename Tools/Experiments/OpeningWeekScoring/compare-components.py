"""Reconcile the Week 1 controls and average each scoring effect over all component orders."""

import argparse
import json
from itertools import permutations
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean

shared = run_path(str(Path(__file__).with_name("compare.py")))
SHARDS = ("matched-first", "matched-second", "heldout-first", "heldout-second")
COMPONENTS = {1: "Play-clock timeouts", 2: "Fourth-down and try decisions", 4: "Offensive installation"}
METRICS = {
    "playClockTimeouts": "Play-clock timeouts",
    "fourthDownTries": "Fourth-down tries",
    "twoPointTries": "Two-point tries",
}


def load(root):
    baseline = shared["read"](root, "redesign")
    full = shared["read"](root, "adaptability")
    rows = [row for shard in SHARDS for row in json.loads((root / f"components-{shard}.json").read_text())]
    records = {}
    for row in rows:
        opening = row["opening"]
        seed, mask = opening["seed"], row["mask"]
        key = seed, mask
        if key in records or seed not in baseline or mask not in range(8):
            raise ValueError(f"Unexpected scenario {key}")
        user, grades, reference = baseline[seed]
        games = {(game["fixture"], game["home"], game["away"]): (game["homePoints"], game["awayPoints"])
                 for game in opening["schedule"] if game["week"] == 1}
        starting = {club["clubID"]: club["openingOffenseGradeSum"] for club in opening["clubs"]}
        if (opening["user"], starting, games.keys()) != (user, grades, reference.keys()):
            raise ValueError(f"Opening controls differ at {key}")
        if len(opening["schedule"]) != 16 or any(min(score) < 0 for score in games.values()):
            raise ValueError(f"Invalid fixture scores at {key}")
        if (mask == 0 and games != reference) or (mask == 7 and games != full[seed][2]):
            raise ValueError(f"Exact Week 1 endpoint scores differ at {key}")
        counts = row["totals"]
        if counts["fixtures"] != len(games) or any(counts[key] < 0 for key in METRICS):
            raise ValueError(f"Invalid decision counts for seed {seed}, mask {mask}")
        per_club = {key: counts[key] / (2 * len(games)) for key in METRICS}
        records[key] = {"points": shared["points"](games), **per_club}
    if set(records) != {(seed, mask) for seed in baseline for mask in range(8)}:
        raise ValueError("Some calendar scenarios are missing")
    return records


def contributions(records, seed, field):
    changes = {bit: [] for bit in COMPONENTS}
    for order in permutations(COMPONENTS):
        mask = 0
        for bit in order:
            changes[bit].append(records[seed, mask | bit][field] - records[seed, mask][field])
            mask |= bit
    effects = {bit: fmean(values) for bit, values in changes.items()}
    difference = records[seed, 7][field] - records[seed, 0][field]
    if not isclose(sum(effects.values()), difference, rel_tol=0, abs_tol=1e-12):
        raise ValueError(f"Unreconciled {field} contributions for calendar {seed}")
    return difference, effects


def render(records):
    print("# Week 1 scoring under the Adaptability revision's three components\n")
    print("The eight combinations replay the same 48 Week 1 calendars. For every calendar, "
          "all-off reproduces the redesign predecessor and all-on reproduces Adaptability, "
          "including the exact scores of all 768 games at each endpoint. Effects average the "
          "increment over the six possible component orders. Intervals resample whole calendars.\n")
    for label, starts in shared["COHORTS"].items():
        seeds = [start + 157 * index for start in starts for index in range(12)]
        print(f"## {label}\n")
        print("| Component | Points per club-game [95% interval] |")
        print("| --- | ---: |")
        games = [contributions(records, seed, "points") for seed in seeds]
        for bit, component in COMPONENTS.items():
            print(f"| {component} | {shared['estimate']([effects[bit] for _, effects in games])} |")
        print(f"| All three | {shared['estimate']([difference for difference, _ in games])} |")
        print("\n| Recorded decisions per club-game | All off | All on |")
        print("| --- | ---: | ---: |")
        for metric, title in METRICS.items():
            off, on = [fmean(records[seed, mask][metric] for seed in seeds) for mask in (0, 7)]
            print(f"| {title} | {off:.3f} | {on:.3f} |")
        print()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", type=Path)
    render(load(parser.parse_args().inputs))
