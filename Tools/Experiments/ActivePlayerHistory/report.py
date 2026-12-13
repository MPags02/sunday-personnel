"""Reduce the paired active-history shard measurements."""
import json
from pathlib import Path
from statistics import median
import sys

MIB = 1024 * 1024
PAIRS = 6


def load(path):
    return json.loads(path.read_text())


def compare(rows, metric, scale=1):
    baseline = median(pair[0][metric] for pair in rows) * scale
    trial = median(pair[1][metric] for pair in rows) * scale
    difference = median(pair[1][metric] - pair[0][metric] for pair in rows) * scale
    return f"{baseline:.3f} | {trial:.3f} | {difference:+.3f}"


def report(root):
    print("# Older active-player histories on Apple Silicon")
    print()
    print("These are isolated player-history shards from verified, unmodified version-8 saves.")
    print("The probe measures their four parallel reads, recent rows and historical lookups.")
    print("It does not measure whole-career open time or memory.")
    for age in (2, 30):
        stage = load(root / f"{age}-stage.json")
        assert stage["completedSeasons"] == age
        assert stage["exactMatches"] == stage["players"] > 0
        assert stage["legacyOrderChecks"] == 4
        assert stage["rows"] >= stage["earlierRows"] >= 0
        assert stage["players"] >= stage["earlierPlayers"] >= 0
        assert (stage["earlierRows"] == 0) == (age == 2)
        pairs = []
        for iteration in range(1, PAIRS + 1):
            pair = [load(root / f"{age}-{key}-{iteration}.json") for key in ("inline", "split")]
            assert [row["layout"] for row in pair] == ["inline", "split"]
            for row in pair:
                assert row["players"] == stage["players"] and row["allRows"] == stage["rows"]
                assert 0 < row["sampledPlayers"] <= 64
                assert row["peakAfter"] >= row["residentAfter"] > 0
                assert all(row[key] >= 0 for key in ("decodeSeconds", "recentSeconds", "historySeconds", "fullScanSeconds"))
                row["residentDelta"] = row["residentAfter"] - row["residentBefore"]
            for key in ("sampledPlayers", "valueCheck"):
                assert pair[0][key] == pair[1][key], (age, iteration, key)
            pairs.append(pair)
        checks = {row["valueCheck"] for pair in pairs for row in pair}
        assert len(checks) == 1, (age, checks)
        moved = stage["earlierRows"] * stage["inlineRowStride"] / MIB
        print(f"\n## {age} completed seasons\n")
        print(f'{stage["earlierRows"]:,} of {stage["rows"]:,} active rows across {stage["earlierPlayers"]:,} players '
              f"move to older pages. Those rows occupy {moved:.2f} MiB of inline array elements before moving, excluding heap ownership.")
        print(f'{stage["exactMatches"]:,} complete player histories matched in order. Four checks covered an '
              "out-of-order import, an empty history and a missing player.")
        print(f'Encoded shards measure {stage["originalBytes"] / MIB:.3f} MiB inline and {stage["splitBytes"] / MIB:.3f} MiB split. '
              f'The one-time split build took {stage["splitBuildSeconds"]:.3f} seconds.')
        print()
        print("| Metric | Inline | Split | Paired delta |")
        print("| --- | ---: | ---: | ---: |")
        for label, key, scale in (
            ("Four shard decode (ms)", "decodeSeconds", 1000),
            ("Resident increase from loaded bytes (MiB)", "residentDelta", 1 / MIB),
            ("Process footprint after shard decode (MiB)", "residentAfter", 1 / MIB),
            ("Process peak through shard decode (MiB)", "peakAfter", 1 / MIB),
            ("Recent reads, 128 passes over sample (ms)", "recentSeconds", 1000),
            ("Complete history, four passes over sample (ms)", "historySeconds", 1000),
            ("Full scan of all history rows (ms)", "fullScanSeconds", 1000),
        ):
            print(f"| {label} | {compare(pairs, key, scale)} |")
    print("\nEach estimate uses six alternating pairs in isolated processes on each identical checkpoint.")


if __name__ == "__main__":
    report(Path(sys.argv[1]))
