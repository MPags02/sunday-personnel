"""Compare paired native measurements for the same complete career."""
import json
import math
from pathlib import Path
from statistics import median
import sys


def read(directory, stem):
    return json.loads((directory / f"{stem}.json").read_text())


def positive_finite(value):
    return type(value) in (int, float) and math.isfinite(value) and value > 0


def main(directory):
    print("# Completed medical history on V10")
    print()
    print("Both layouts must preserve complete careers, selected medical files, exact quotes, "
          "next-week outcomes, and byte-exact backups.")
    print()
    print("| Age | Metric | Control median | Filed median | Paired median change | Filed improved |")
    print("| ---: | --- | ---: | ---: | ---: | ---: |")
    summary = []
    for age in (15, 30):
        migration = read(directory, f"{age}-migration")
        workload = migration["workload"]
        quote_players = workload["playerIDs"]
        selected = workload["selected"]
        assert len(quote_players) == len(set(quote_players)) and 16 <= len(quote_players) <= 48
        assert selected in quote_players and migration["movedPlayers"] >= len(quote_players)
        assert positive_finite(migration["elapsedSeconds"])

        pairs = []
        for pair in range(1, 5):
            rows = [read(directory, f"{age}-{arm}-{pair}") for arm in ("control", "filed")]
            assert [row["arm"] for row in rows] == ["control", "filed"]
            assert all(row["years"] == age and row["selected"] == selected for row in rows)
            assert rows[0]["lines"] == rows[1]["lines"] > 0
            assert all(row["quoteCount"] == 2 * len(quote_players) for row in rows)
            pairs.append(rows)
        for key, name, units, scale in (
            ("openSeconds", "Cold open", "s", 1),
            ("historySeconds", "Selected medical history", "ms", 1000),
            ("quoteSeconds", "Club and agent quote pool", "ms", 1000),
            ("retainedBytes", "Retained footprint", "MiB", 2 ** -20),
            ("peakBytes", "Peak footprint", "MiB", 2 ** -20),
            ("saveBytes", "Primary size", "MB", 1e-6),
        ):
            assert all(positive_finite(row[key]) for pair in pairs for row in pair)
            before = [control[key] * scale for control, _ in pairs]
            after = [filed[key] * scale for _, filed in pairs]
            changes = [right - left for left, right in zip(before, after)]
            print(f"| {age} | {name} | {median(before):.3f} {units} | {median(after):.3f} {units} | "
                  f"{median(changes):+.3f} {units} | {sum(change < 0 for change in changes)}/4 |")
        writes = [read(directory, f"{age}-{arm}-warm") for arm in ("control", "filed")]
        assert [row["arm"] for row in writes] == ["control", "filed"]
        assert all(row["reusedVault"] is True and positive_finite(row["elapsedSeconds"]) for row in writes)
        change_ms = (writes[1]["elapsedSeconds"] - writes[0]["elapsedSeconds"]) * 1000
        summary.append(f"- After {age} seasons, migrating {migration['movedPlayers']} medical files "
                       f"took {migration['elapsedSeconds']:.3f} s. The single matched warm save "
                       f"changed {change_ms:+.1f} ms. Both saves reused their existing vault.")
    print()
    print("\n".join(summary))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
