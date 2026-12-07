"""Separate the first-wrap and later-pursuit running-back effects."""

import json
from pathlib import Path
from statistics import fmean
import sys

from compare_traits import COHORTS, outcomes


REVISIONS = {
    "Neither": "025639936ac6f16a4b1024d682cfd59890f812d5",
    "First wrap": "e5b2622feaf3bcc148d53af0974b3ec9d2c253a2",
    "Later pursuit": "aa4064b7f29410b6d75e6b03f4f1b61df6727424",
    "Both": "0e7e8c9afb3b62d12503cf79a4833ca16de3e905",
}


def metrics(row):
    values = outcomes(row)
    return {
        "Raw spread": values["rawSpread"],
        "Situation-adjusted spread": values["adjustedSpread"],
        "Bottom-quartile YPC": values["bottomQuartile"],
        "League YPC": values["yardsPerCarry"],
        "Points per club-game": values["points"],
        "After-contact variance": values["afterChartedContact"],
        "20+ gains per 100 carries": 100 * row["counts"]["gains20Plus"] / row["counts"]["backCarries"],
        "Fumbles per 100 carries": 100 * row["counts"].get("fumbles", 0) / row["counts"]["backCarries"],
        "Escapes per 100 charted contacts":
            100 * row["chartYardsAfterContact"]["chartedEscaped"]["carries"] / row["chartedContact"],
    }


def compare(replays):
    seeds = {str(seed) for cohort in COHORTS.values() for seed in cohort}
    fixtures = replays["Neither"]["fixtureDigests"]
    if set(fixtures) != seeds:
        raise ValueError("Expected all six original opening-roster calendars")
    for label, data in replays.items():
        if data["engineRevision"] != REVISIONS[label] or data["fixtureDigests"] != fixtures:
            raise ValueError(f"Wrong engine or fixtures for {label}")
        if set(data["seeds"]) != seeds or any(
            set(arms) != {"opening"} or arms["opening"]["clubGames"] != 544 for arms in data["seeds"].values()
        ):
            raise ValueError(f"Missing opening-roster outcomes for {label}")
    measured = {}
    print("# Running-back escape effects by contact stage")
    for cohort, members in COHORTS.items():
        rows = {
            label: [metrics(data["seeds"][str(seed)]["opening"]) for seed in members]
            for label, data in replays.items()
        }
        labels = next(iter(rows.values()))[0].keys()
        print(f"\n## {cohort}\n")
        print("| Measure | Neither | First wrap | Later pursuit | Both | First-wrap effect | Pursuit effect | Interaction |")
        print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
        output = {}
        for metric in labels:
            groups = [[row[metric] for row in rows[label]] for label in REVISIONS]
            paired = list(zip(*groups))
            output[metric] = {
                **{label: fmean(values) for label, values in zip(REVISIONS, groups)},
                "First-wrap effect": fmean(((b - a) + (d - c)) / 2 for a, b, c, d in paired),
                "Pursuit effect": fmean(((c - a) + (d - b)) / 2 for a, b, c, d in paired),
                "Interaction": fmean(d - c - b + a for a, b, c, d in paired),
            }
            means = list(output[metric].values())
            values = " | ".join(f"{value:.3f}" if i < 4 else f"{value:+.3f}"
                                for i, value in enumerate(means))
            print(f"| {metric} | {values} |")
        measured[cohort] = output
    return measured


if __name__ == "__main__":
    summaries = [json.loads(Path(file).read_text()) for file in sys.argv[1:5]]
    result = compare(dict(zip(REVISIONS, summaries)))
    Path(sys.argv[5]).write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
