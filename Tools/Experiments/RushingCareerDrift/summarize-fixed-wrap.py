"""Summarize the matched first-wrap observer in the eight released careers."""

import argparse
import json
from pathlib import Path
from runpy import run_path

prior = run_path(str(Path(__file__).with_name("compare-escape-careers.py")))
COHORTS = prior["COHORTS"]
SEEDS = prior["SEEDS"]
paired_estimate = prior["paired_estimate"]
AGES = (1, 6)
BANDS = ("under 65", "65 to under 80", "80 and higher")
COUNTS = ("carries", "controlYards", "trialYards", "moreYards", "fewerYards", "controlLong", "trialLong",
          "controlEscapes", "trialEscapes", "gainedEscapes", "lostEscapes", "laneChanges", "contactChanges",
          "contactDepthChanges", "randomStateChanges")


def load(root):
    results = {}
    for cohort, seeds in COHORTS.items():
        path = root / f"fixed-wrap-{cohort}.jsonl"
        rows = [json.loads(line) for line in path.read_text().splitlines()]
        if [(row["seed"], row["age"]) for row in rows] != [(seed, age) for seed in seeds for age in AGES]:
            raise ValueError(f"Incomplete or unordered replay rows in {path}")
        for row in rows:
            bands = row["powerBands"]
            if bands.keys() != set(BANDS):
                raise ValueError("Missing runner-power band")
            for totals in bands.values():
                if totals.keys() != set(COUNTS):
                    raise ValueError("Unexpected handoff counts")
                carries = totals["carries"]
                if not (carries > 0 and totals["moreYards"] + totals["fewerYards"] <= carries
                        and totals["trialEscapes"] - totals["controlEscapes"] == totals["gainedEscapes"] - totals["lostEscapes"]
                        and all(0 <= totals[key] <= carries for key in COUNTS if key not in {"controlYards", "trialYards"})):
                    raise ValueError("Handoff or escape transitions do not reconcile")
            results[row["seed"], row["age"]] = bands
    return results


def aggregate(bands):
    return {key: sum(band[key] for band in bands) for key in COUNTS}


def yard_change(row):
    return (row["trialYards"] - row["controlYards"]) / row["carries"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path, help="folder with the two unzipped fixed-wrap JSONL files")
    results = load(parser.parse_args().artifacts)
    print("| Career season | Runner power | Handoffs | Change in yards per handoff [95% interval] | Gained escapes | Lost escapes | Change in 20+ gains per 100 handoffs |")
    print("| --- | --- | ---: | ---: | ---: | ---: | ---: |")
    for age in AGES:
        for band in (*BANDS, "All"):
            rows = [results[seed, age][band] if band != "All" else aggregate(results[seed, age].values()) for seed in SEEDS]
            total = aggregate(rows)
            effect = paired_estimate([yard_change(row) for row in rows])
            low, high = effect["interval"]
            long_gain_change = 100 * (total["trialLong"] - total["controlLong"]) / total["carries"]
            print(f"| {age} | {band} | {total['carries']:,} | {effect['mean']:+.3f} [{low:+.3f}, {high:+.3f}]"
                  f" | {total['gainedEscapes']:,} | {total['lostEscapes']:,} | {long_gain_change:+.3f} |")

    total = aggregate(band for season in results.values() for band in season.values())
    print("\n| In-play differences | Count |")
    print("| --- | ---: |")
    for label, key in (("Run lane", "laneChanges"), ("First-contact defender or presence", "contactChanges"),
                       ("First-contact depth or availability", "contactDepthChanges"), ("Ending game RNG state", "randomStateChanges")):
        print(f"| {label} | {total[key]:,} |")
    print(f"\nTotal handoffs across both ages and all eight careers = {total['carries']:,}.")


if __name__ == "__main__":
    main()
