"""Verify matched open traces and summarize archive work and observed memory."""
import json
from math import isfinite
from pathlib import Path
from statistics import median
import sys

root = Path(sys.argv[1])
workers = {f"player-shard-{index}" for index in range(4)} | {"live-career", "season-vault", "retired-histories"}
vault_steps = ("vault-expand", "vault-decode", "vault-validate-transactions",
               "vault-validate-medical", "vault-open-film")
vault_fields = tuple(f"vault-field-{key}" for key in (
    "container", "cutoff", "film", "filedFilm", "playoffBooks", "leagueGames", "transactions",
    "filedTransactions", "injuries", "filedMedical", "retirees", "draftClasses",
))
expected = workers | {"decode", "envelope", "parallel-archives", "vault-restore", "live-validation"} | set(vault_steps) | set(vault_fields)
mib = 1048576
film_fields = ('key-plays', 'box-bytes', 'box-packing')


def assert_sequential(phases, parent, children):
    outer = phases[parent]
    ended = outer["started"]
    for name in children:
        inner = phases[name]
        assert ended <= inner["started"] <= inner["ended"] <= outer["ended"], name
        ended = inner["ended"]


def row_summary(spans, name):
    elapsed = median(row[name]["ended"] - row[name]["started"] for row in spans)
    memory = median(row[name]["bytesAfter"] for row in spans)
    return f"| {name} | {elapsed*1000:.1f} ms | {memory/mib:.2f} MiB |"


print("# Inline archived film reads on Apple Silicon")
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
    assert all(not row["phases"] and "filmReads" not in row for row in plain)
    assert all(isfinite(row["elapsed"]) and row["elapsed"] > 0 and 0 < row["retained"] <= row["peak"]
               for row in plain + traced)
    spans, film_details = [], []
    for row in traced:
        phases = {item["name"]: item for item in row["phases"]}
        assert len(row["phases"]) == len(phases) and set(phases) == expected
        decode, archive = phases["decode"], phases["parallel-archives"]
        assert decode["ended"] - decode["started"] <= row["elapsed"]
        for phase in phases.values():
            assert decode["started"] <= phase["started"] <= phase["ended"] <= decode["ended"]
            assert 0 < phase["bytesAfter"] <= phase["peakAfter"] <= row["peak"]
        assert all(archive["started"] <= phases[name]["started"] <= phases[name]["ended"] <= archive["ended"] for name in workers)
        assert_sequential(phases, "season-vault", vault_steps)
        assert_sequential(phases, "vault-decode", vault_fields)
        spans.append(phases)
        reads = row["filmReads"]
        assert set(reads) == set(film_fields)
        for detail in reads.values():
            assert all(isinstance(detail[key], int) and detail[key] > 0 for key in ("calls", "units", "nanoseconds"))
        assert reads["box-bytes"]["calls"] == reads["box-packing"]["calls"] <= reads["key-plays"]["calls"]
        assert reads["box-bytes"]["units"] == reads["box-packing"]["units"]
        film = phases["vault-field-film"]
        total = (film["ended"] - film["started"]) * 1e9
        child = sum(row["nanoseconds"] for row in reads.values())
        assert 0 < child <= total
        film_details.append((reads, total - child))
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
        print(row_summary(spans, name))
    print("\nThe next table isolates sequential work inside the vault worker. The field measures are nested inside vault-decode.")
    print("Process memory readings include the other open workers.")
    print("\n| Vault phase | Median elapsed | Median process footprint at end |")
    print("| --- | ---: | ---: |")
    for name in vault_steps:
        print(row_summary(spans, name))
        if name == "vault-decode":
            for field in vault_fields:
                print(row_summary(spans, field))

    print("\nThe film breakdown counts key-play reads and box books on the inline vault thread.")
    print("The remainder includes film headers, array decoding and timing overhead.")
    print()
    print("| Inline film work | Calls | Input units | Median time |")
    print("| --- | ---: | ---: | ---: |")
    for field in film_fields:
        rows = [samples[field] for samples, _ in film_details]
        calls, units = rows[0]["calls"], rows[0]["units"]
        assert all(row["calls"] == calls and row["units"] == units for row in rows)
        unit = "plays" if field == "key-plays" else "bytes"
        elapsed = median(row["nanoseconds"] for row in rows) / 1e6
        print(f"| {field} | {calls:,} | {units:,} {unit} | {elapsed:.1f} ms |")
    remainder = median(rest for _, rest in film_details) / 1e6
    print(f"| Remaining work | — | — | {remainder:.1f} ms |")
