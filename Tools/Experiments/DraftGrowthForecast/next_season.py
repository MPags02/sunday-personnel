"""Compare a year-two forecast before and after seeing a rookie's first season of work."""

import argparse
import json
from pathlib import Path
from statistics import median

from compare import FAMILIES, HELD_OUT, TRAIN, cohort, forecast, groups


def second_year_change(player, skill):
    first, second = player["springs"]
    return second["skills"][skill] - first["skills"][skill]


def snap_group(snaps):
    if snaps == 0:
        return "none"
    return "under500" if snaps < 500 else "500plus"


def comparisons(player, model):
    workload = snap_group(player["springs"][0]["positionSnaps"])
    for bucket in groups(player, "publicDraftInformation"):
        if model == "recordedRookieWork":
            yield ("work", workload, *bucket)
        yield ("draft", *bucket)


def evaluate(directory, output):
    training = [p for p in cohort(directory, TRAIN)[0] if p["position"] not in ("K", "P")]
    held = [p for p in cohort(directory, HELD_OUT)[0] if p["position"] not in ("K", "P")]
    line = [p for p in held if FAMILIES[p["position"]] == "OL"]
    examples = {}
    for label in ("none", "under500", "500plus"):
        players = [p for p in line if snap_group(p["springs"][0]["positionSnaps"]) == label]
        examples[label] = {
            "linemen": len(players),
            "medianNextSeasonSnaps": median(p["springs"][1]["positionSnaps"] for p in players),
            "medianNextSeasonTechniqueGain": round(median(second_year_change(p, "technique") for p in players), 3),
        }
    report = {
        "training": len(training), "heldOut": len(held), "offensiveLine": examples,
        "forecasts": {
            model: forecast(training, held, model, grouping=comparisons, outcome=second_year_change)
            for model in ("publicDraftInformation", "recordedRookieWork")
        },
    }
    output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    evaluate(args.directory, args.report)
