"""Summarize the matched second-season quarterback pressure replays."""

import argparse
import json
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean

paired = run_path(str(Path(__file__).resolve().parents[1] / "RushingCareerDrift/compare-escape-careers.py"))
controls = run_path(str(Path(__file__).with_name("released-474-sacks.py")))
ARMS = ("recognition", "escape", "combined")
LABELS = {
    "first": "Season one",
    "second": "Season two",
    "recognition": "Season-two recognition awareness",
    "escape": "Season-two escape speed",
    "combined": "Both season-two inputs",
}


def observations(game):
    ledger, decisions = game["ledger"], game["decisions"]
    total = ledger["total"]
    opportunities = total["attempts"] + total["sacks"]
    sampled = decisions["decisions"]
    if not (
        ledger["games"] == 272 and 0 < sampled <= ledger["chartedDropbacks"]
        and 0 < decisions["sacks"] <= total["sacks"] < opportunities
        and 0 < total["pressuredSacks"] <= min(total["pressured"], total["sacks"])
        and total["pressured"] <= total["charted"] <= ledger["chartedDropbacks"]
        and all(0 <= decisions[key] <= sampled for key in ("recognized", "scrambles", "discards"))
    ):
        raise ValueError("Invalid sack or pressure-decision ledger")
    return (
        100 * total["sacks"] / opportunities,
        100 * total["pressured"] / total["charted"],
        100 * total["pressuredSacks"] / total["pressured"],
        100 * decisions["recognized"] / sampled,
        100 * decisions["scrambles"] / sampled,
        100 * decisions["discards"] / sampled,
    )


def load(artifacts, archived_controls):
    rows = []
    for cohort, seeds in paired["COHORTS"].items():
        path = artifacts / f"early-pressure-{cohort}.jsonl"
        records = [json.loads(line) for line in path.read_text().splitlines()]
        if tuple(row["seed"] for row in records) != seeds:
            raise ValueError(f"Incomplete or unordered careers in {path}")
        for row in records:
            reference = archived_controls[str(row["seed"])]
            for season, age in (("first", "1"), ("second", "2")):
                ledger = row[season]["ledger"]
                totals = {
                    "games": ledger["games"],
                    "passAttempts": ledger["total"]["attempts"],
                    "sacksTaken": ledger["total"]["sacks"],
                    "chartedDropbacks": ledger["chartedDropbacks"],
                }
                if totals != reference[age]:
                    raise ValueError(f"Archived control differs for seed {row['seed']}, season {age}")
            first, second = (row[season]["decisions"] for season in ("first", "second"))
            for shift, skill in (("awarenessShift", "awareness"), ("speedShift", "speed")):
                difference = (first[skill + "Thousandths"] / first["decisions"]
                              - second[skill + "Thousandths"] / second["decisions"]) / 1000
                if not isclose(row[shift], difference, abs_tol=1e-12):
                    raise ValueError(f"Input shift differs for seed {row['seed']}")
            if set(row["variants"]) != set(ARMS):
                raise ValueError(f"Unexpected replay arms for seed {row['seed']}")
            rows.append(row)
    return rows


def render(rows):
    arms = {arm: [observations(row[arm] if arm in row else row["variants"][arm]) for row in rows]
            for arm in LABELS}
    print("| Arm | Sack rate (%) | Charted pressure (%) | Sacks per 100 charted pressures | Recognized (%) | Scrambled (%) | Discarded (%) |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    for arm, values in arms.items():
        print(f"| {LABELS[arm]} | " + " | ".join(f"{fmean(column):.3f}" for column in zip(*values)) + " |")

    print("\n| Comparison | Sack rate | Charted pressure | Sacks per 100 charted pressures | Recognized | Scrambled | Discarded |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    for arm in ("first", *ARMS):
        differences = zip(*(tuple(x - y for x, y in zip(trial, control))
                            for trial, control in zip(arms[arm], arms["second"])))
        changes = [controls["cell"](paired["paired_estimate"](values)) for values in differences]
        print(f"| {LABELS[arm]} minus season two | " + " | ".join(changes) + " |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path, help="folder holding the two unpacked JSONL files")
    parser.add_argument("archived_controls", type=Path, help="control ledger from the replay observer")
    args = parser.parse_args()
    render(load(args.artifacts, json.loads(args.archived_controls.read_text())))


if __name__ == "__main__":
    main()
