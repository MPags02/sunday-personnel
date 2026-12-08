"""Profile one real V8 checkpoint under the released and two instrumented readers."""

import hashlib
import json
import math
from pathlib import Path
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory

CAREER_ID = "00000000-0000-4000-8000-000000000444"
ORDERS = (("control", "typed", "direct"), ("typed", "direct", "control"), ("direct", "control", "typed"))
PHASES = ("openSeasonPage", "decodeCountPlists", "indexStatNames", "writeCountStreams",
          "encodeIndexedSeason", "packIndexedSeason", "encodeOuterVault", "packOuterVault")
SAVE_METRICS = (("Complete save bytes", "savedBytes"), ("Stored vault bytes", "savedVaultBytes"),
                ("Read old checkpoint (s)", "legacyOpenSeconds"), ("First save (s)", "firstSaveSeconds"),
                ("Reopen new checkpoint (s)", "reopenedSeconds"), ("Read oldest league log (s)", "selectedSeasonSeconds"),
                ("Cached save (s)", "cachedSaveSeconds"))


def measure(root, age):
    checkpoints = root / "checkpoints"
    control = root / "control" / "probe"
    indexed = root / "indexed" / "probe"
    subprocess.run([control, "prepare", checkpoints, "1"], check=True)
    if age > 1:
        subprocess.run([control, "prepare", checkpoints, str(age), "1"], check=True)
    source = checkpoints / str(age) / f"{CAREER_ID}.career"
    digest = hashlib.sha256()
    with source.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    print(f"Checkpoint SHA-256 {digest.hexdigest()}.", flush=True)
    results = {arm: [] for arm in ORDERS[0]}

    for order in ORDERS:
        for arm in order:
            probe = control if arm == "control" else indexed
            with TemporaryDirectory(prefix=f"{arm}-", dir=root) as output:
                result = json.loads(subprocess.check_output([probe, "compare", source, output, str(age), arm]))
                assert (result["arm"], result["age"], result["sourceVersion"]) == (arm, age, 8)
                results[arm].append(result)
                print(json.dumps(result, sort_keys=True), flush=True)

    assert len({row["sourceBytes"] for samples in results.values() for row in samples}) == 1
    migrated = results["typed"] + results["direct"]
    assert len({row["indexedGameDigest"] for row in migrated}) == 1, "Indexed season bytes differed."
    assert len({(row["migrationPages"], row["migrationGames"]) for row in migrated}) == 1
    for row in migrated:
        assert row["savedVersion"] == 9
        assert row["migrationPages"] >= age and row["migrationGames"] > 0
        assert set(row["migrationPhases"]) == set(PHASES)
        elapsed = list(row["migrationPhases"].values())
        assert all(math.isfinite(seconds) and seconds > 0 for seconds in elapsed)
        assert sum(elapsed) <= row["firstSaveSeconds"]
        assert 0 <= row["countReaderFallbacks"] <= row["migrationGames"]
    assert all(row["savedVersion"] == 8 and not row["migrationPhases"] for row in results["control"])
    assert all(row["countReaderFallbacks"] == 0 for row in results["typed"])

    print(f"\n## Profiling the first save at career age {age}\n")
    print("| Measure | Released V8 | Typed V9 | Direct V9 |")
    print("| --- | ---: | ---: | ---: |")
    for label, key in SAVE_METRICS:
        values = [median(row[key] for row in results[arm]) for arm in ORDERS[0]]
        cells = [f"{value:.3f}" if key.endswith("Seconds") else f"{value:,.0f}" for value in values]
        print(f"| {label} | {' | '.join(cells)} |")
    for phase in PHASES:
        typed, direct = [median(row["migrationPhases"][phase] for row in results[arm]) for arm in ("typed", "direct")]
        print(f"| {phase} (s) | | {typed:.3f} | {direct:.3f} |")
    before, after = (results[arm] for arm in ("typed", "direct"))
    delta = median(right["firstSaveSeconds"] - left["firstSaveSeconds"] for left, right in zip(before, after))
    fallback_counts = ", ".join(str(row["countReaderFallbacks"]) for row in after)
    print(f"\nPaired median first-save change was {delta:+.3f} s. Direct-reader fallback counts were {fallback_counts}.")
    print("Typed and direct V9 had identical indexed game pages and restored the original career.")


if __name__ == "__main__":
    measure(Path(sys.argv[1]), int(sys.argv[2]))
