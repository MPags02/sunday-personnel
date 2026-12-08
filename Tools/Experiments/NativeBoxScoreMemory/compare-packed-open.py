"""Verify matched open traces and summarize archive work and observed memory."""
import json
from math import isfinite
from pathlib import Path
from statistics import median
import sys

root = Path(sys.argv[1])
workers = {f"player-shard-{index}" for index in range(4)} | {"live-career", "season-vault", "retired-histories"}
expected = workers | {"decode", "envelope", "parallel-archives", "vault-restore", "live-validation"}
mib = 1048576
print("# Packed V8 open phases on Apple Silicon")
print()
print("The archive workers overlap. Their elapsed times and process-wide memory readings cannot be added.")
for age in (2, 30):
    groups = {arm: [json.loads((root / f"{age}-{arm}-{pair}.json").read_text()) for pair in range(1, 5)]
              for arm in ("plain", "profiled")}
    plain, traced = groups.values()
    layout = plain[0]["layout"]
    assert all(row["layout"] == layout for row in plain + traced)
    assert layout["filedPlayers"] >= 0
    assert all(layout[key] > 0 for key in ("activePlayers", "activeRows", "activeRowBytes", "books"))
    assert all(not row["phases"] for row in plain)
    assert all(isfinite(row["elapsed"]) and row["elapsed"] > 0 and 0 < row["retained"] <= row["peak"]
               for row in plain + traced)
    spans = []
    for row in traced:
        phases = {item["name"]: item for item in row["phases"]}
        assert len(row["phases"]) == len(phases) and set(phases) == expected
        decode, archive = phases["decode"], phases["parallel-archives"]
        assert decode["ended"] - decode["started"] <= row["elapsed"]
        for phase in phases.values():
            assert decode["started"] <= phase["started"] <= phase["ended"] <= decode["ended"]
            assert 0 < phase["bytesAfter"] <= phase["peakAfter"] <= row["peak"]
        assert all(archive["started"] <= phases[name]["started"] <= phases[name]["ended"] <= archive["ended"] for name in workers)
        spans.append(phases)
    delta_ms = median((right["elapsed"] - left["elapsed"]) * 1000 for left, right in zip(plain, traced))
    print(f"\n## {age} completed seasons\n")
    print(f"Plain open median {median(row['elapsed'] for row in plain):.3f} s and "
          f"{median(row['peak'] for row in plain)/mib:.2f} MiB peak. Instrumentation median paired cost {delta_ms:+.1f} ms.")
    print(f"\n{layout['activePlayers']:,} decoded player records hold {layout['activeRows']:,} rows and "
          f"{layout['activeRowBytes']/mib:.2f} MiB of inline row payload, excluding heap references, "
          f"array capacity and allocator overhead. Filed careers {layout['filedPlayers']:,}. Archived books {layout['books']:,}.")
    print("\n| Phase | Median elapsed | Median footprint at end |")
    print("| --- | ---: | ---: |")
    for name in ("decode", "envelope", "parallel-archives", "live-career", "season-vault", "retired-histories",
                 *(f"player-shard-{i}" for i in range(4)), "vault-restore", "live-validation"):
        elapsed = median(row[name]["ended"] - row[name]["started"] for row in spans)
        memory = median(row[name]["bytesAfter"] for row in spans)
        print(f"| {name} | {elapsed*1000:.1f} ms | {memory/mib:.2f} MiB |")
