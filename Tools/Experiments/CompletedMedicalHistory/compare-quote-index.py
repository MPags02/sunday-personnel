"""Compare matched medical filing measurements on Apple Silicon."""

import json
import math
from pathlib import Path
from statistics import median
import sys


ARMS = ("inline", "filed", "indexed")
METRICS = (
    ("Cold open", "openSeconds", "s", 1),
    ("Selected medical history", "historySeconds", "ms", 1000),
    ("Club and agent quote pool", "quoteSeconds", "ms", 1000),
    ("Retained footprint", "retainedBytes", "MiB", 2 ** -20),
    ("Peak footprint", "peakBytes", "MiB", 2 ** -20),
    ("Primary size", "saveBytes", "MB", 1e-6),
)


def load(directory, name):
    return json.loads((directory / f"{name}.json").read_text())


def measured(value):
    return isinstance(value, (float, int)) and math.isfinite(value) and value > 0


def main(directory):
    print("# Contract pricing with indexed completed medical histories\n")
    print("The three layouts use the same careers. Matching includes full injury histories, every quote, "
          "the following week and byte-exact backups. Ages are completed seasons.\n")
    print("| Age | Measure | Inline median | Filed median | Indexed median | Indexed vs filed, paired |")
    print("| ---: | --- | ---: | ---: | ---: | ---: |")
    for age in (15, 30):
        prior, indexed = [load(directory, f"{age}-{arm}-migration") for arm in ("filed", "indexed")]
        assert prior["workload"] == indexed["workload"] and prior["movedPlayers"] == indexed["movedPlayers"]
        workload = prior["workload"]
        assert workload["selected"] in workload["playerIDs"]
        expected_quotes = 2 * len(workload["playerIDs"])
        pairs = []
        for number in range(1, 5):
            observations = [load(directory, f"{age}-{arm}-{number}") for arm in ARMS]
            assert [row["arm"] for row in observations] == ["control", "filed", "filed"]
            assert all(row["years"] == age and row["selected"] == workload["selected"] and
                       row["quoteCount"] == expected_quotes for row in observations)
            assert len({row["lines"] for row in observations}) == 1 and observations[0]["lines"] > 0
            pairs.append(observations)
        for label, key, unit, scale in METRICS:
            assert all(measured(row[key]) for pair in pairs for row in pair)
            series = [[row[key] * scale for row in group] for group in zip(*pairs)]
            columns = " | ".join(f"{median(values):.3f} {unit}" for values in series)
            change = median(right - left for left, right in zip(series[1], series[2]))
            print(f"| {age} | {label} | {columns} | {change:+.3f} {unit} |")

        warm = [load(directory, f"{age}-{arm}-warm") for arm in ARMS]
        assert [row["arm"] for row in warm] == ["control", "filed", "filed"]
        assert all(row["reusedVault"] and measured(row["elapsedSeconds"]) for row in warm)
        assert measured(prior["elapsedSeconds"]) and measured(indexed["elapsedSeconds"])
        warm_shift = 1000 * (warm[2]["elapsedSeconds"] - warm[1]["elapsedSeconds"])
        print(f"| {age} | One matched warm save | {warm[0]['elapsedSeconds']:.3f} s | "
              f"{warm[1]['elapsedSeconds']:.3f} s | {warm[2]['elapsedSeconds']:.3f} s | {warm_shift:+.1f} ms |")
        indexing_shift = 1000 * (indexed["elapsedSeconds"] - prior["elapsedSeconds"])
        print(f"| {age} | Migrate {indexed['movedPlayers']:,} files |  | {prior['elapsedSeconds']:.3f} s | "
              f"{indexed['elapsedSeconds']:.3f} s | {indexing_shift:+.1f} ms |")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
