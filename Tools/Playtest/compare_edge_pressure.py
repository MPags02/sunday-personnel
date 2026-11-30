"""Fit or replay a league comparison using only pre-contact information."""
import argparse
from collections import defaultdict
import csv
import json
import math
from pathlib import Path


def read_opportunities(paths):
    rows = []
    for path in paths:
        with Path(path).open(encoding="utf-8-sig", newline="") as source:
            for row in csv.DictReader(source, delimiter="\t"):
                if row["position"] != "OT":
                    continue
                rows.append({
                    "group": (row["read"], row["rushers"], row["help"]),
                    "time": int(row["route_ms"]) / 1000,
                    "y": int(row["first_pressure"]),
                    "old": int(row["old_percent"]) / 100,
                    "name": row["name"],
                    "season": (row["league"], row["year"]),
                    "more": int(row["additional_pressure"]),
                })
    return rows


def sigmoid(value):
    return 1 / (1 + math.exp(-min(25, max(-25, value))))


def fit(rows):
    cells = defaultdict(list)
    for row in rows:
        cells[row["group"]].append(row)

    priors = {}
    for group, sample in cells.items():
        peers = [row for row in rows if row["group"][:2] == group[:2]]
        peer_rate = sum(row["y"] for row in peers) / len(peers)
        priors[group] = (1 + sum(row["y"] for row in sample) + 30 * peer_rate) / (32 + len(sample))

    means = {group: sum(row["time"] for row in sample) / len(sample) for group, sample in cells.items()}
    intercept = {group: math.log(p / (1 - p)) for group, p in priors.items()}
    slopes = {group[0]: 0 for group in cells}
    for _ in range(18):
        gradients = defaultdict(lambda: [0, 0])
        for group, sample in cells.items():
            family = group[0]
            residual = sum(row["y"] for row in sample)
            precision = 0
            for row in sample:
                delay = row["time"] - means[group]
                chance = sigmoid(intercept[group] + slopes[family] * delay)
                residual -= chance
                variance = chance * (1 - chance)
                precision += variance
                gradients[family][0] += delay * (row["y"] - chance)
                gradients[family][1] += delay * delay * variance
            prior_chance = sigmoid(intercept[group])
            residual += 32 * (priors[group] - prior_chance)
            precision += 32 * prior_chance * (1 - prior_chance)
            intercept[group] += residual / max(1, precision)
        for family, (residual, precision) in gradients.items():
            step = (residual - 2 * slopes[family]) / (precision + 2)
            slopes[family] = min(3, max(0, slopes[family] + step))

    return {
        "cells": {"|".join(group): {
            "n": len(cells[group]), "family": chance,
            "mid": means[group], "intercept": intercept[group],
        } for group, chance in priors.items()},
        "slopes": slopes,
    }


def score(model, rows):
    def accumulator():
        return {"n": 0, "y": 0, "additional": 0, "expected": [0, 0, 0],
                "brier": [0, 0, 0], "loss": [0, 0, 0]}

    summary = defaultdict(accumulator)
    for row in rows:
        group = row["group"]
        cell = model["cells"].get("|".join(group))
        if cell is None:
            cell = model["cells"]["|".join((group[0], group[1], "solo"))]
        planned = sigmoid(cell["intercept"] + model["slopes"][group[0]] * (row["time"] - cell["mid"]))
        # The actual historical game reducer retains integer hundredths per assignment.
        estimates = [min(.99, max(.01, math.floor(p * 100 + .5) / 100))
                     for p in [row["old"], cell["family"], planned]]
        season = " ".join(row["season"])
        cuts = ["ALL", group[0], " ".join(group[:2]), " ".join(group),
                season, f"name {season} {row['name']}"]
        for cut in cuts:
            result = summary[cut]
            result["n"] += 1
            result["y"] += row["y"]
            result["additional"] += row["more"]
            for i, chance in enumerate(estimates):
                result["expected"][i] += chance
                result["brier"][i] += (row["y"] - chance) ** 2
                result["loss"][i] -= math.log(chance if row["y"] else 1 - chance)
    for result in summary.values():
        for key in ("expected", "brier", "loss"):
            divisor = 1 if key == "expected" else result["n"]
            result[key] = [round(value / divisor, 6) for value in result[key]]
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["fit", "score"])
    parser.add_argument("model", type=Path)
    parser.add_argument("inputs", nargs="+")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    rows = read_opportunities(args.inputs)
    if args.mode == "fit":
        model = fit(rows)
        args.model.write_text(json.dumps(model, indent=2, sort_keys=True) + "\n")
    else:
        model = json.loads(args.model.read_text())
    results = score(model, rows)
    args.output.write_text(json.dumps(results, indent=2, sort_keys=True) + "\n")
    print(json.dumps({key: results[key] for key in ("ALL", "deep", "short", "screen")}, indent=1))


if __name__ == "__main__":
    main()
