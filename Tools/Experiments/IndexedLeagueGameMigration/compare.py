"""Measure the same two verified career checkpoints with both precompiled engines."""
import json
from pathlib import Path
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory

ID = "00000000-0000-4000-8000-000000000444"
SAMPLES = 3


def measure(root):
    checkpoints = root / "checkpoints"
    control = root / "control" / "probe"
    for age, previous in [(1, None), (30, "1")]:
        steps = [str(control), "prepare", str(checkpoints), str(age)]
        if previous:
            steps.append(previous)
        subprocess.run(steps, check=True)
        source = checkpoints / str(age) / f"{ID}.career"
        results = {"control": [], "candidate": []}
        for trial in range(SAMPLES):
            order = ("control", "candidate") if trial % 2 == 0 else ("candidate", "control")
            for arm in order:
                probe = root / arm / "probe"
                with TemporaryDirectory(prefix=f"migration-{age}-{arm}-", dir=root) as output:
                    args = [str(probe), "compare", str(source), output, str(age), arm]
                    result = json.loads(subprocess.check_output(args))
                    assert (result["arm"], result["age"]) == (arm, age)
                    results[arm].append(result)
                    print(json.dumps(result, sort_keys=True), flush=True)
        print(f"\n## Career age {age}\n")
        print("| Check | Control median | Candidate median |")
        print("| --- | ---: | ---: |")
        metrics = [("Complete save bytes", "savedBytes"), ("Stored vault bytes", "savedVaultBytes"),
                   ("Read old checkpoint (s)", "legacyOpenSeconds"), ("First save (s)", "firstSaveSeconds"),
                   ("Reopen new checkpoint (s)", "reopenedSeconds"), ("Read oldest league log (s)", "selectedSeasonSeconds"),
                   ("Cached save (s)", "cachedSaveSeconds"), ("Archive rebuild (s)", "rebuildSeconds"), ("Indexed seasons", "indexedSeasons"), ("Rebuilt save bytes", "rebuiltBytes")]
        for label, key in metrics:
            values = [median(row[key] for row in results[arm]) for arm in ("control", "candidate")]
            cells = [f"{value:.3f}" if key.endswith("Seconds") else f"{value:,.0f}" for value in values]
            print(f"| {label} | {cells[0]} | {cells[1]} |")


if __name__ == "__main__":
    measure(Path(sys.argv[1]))
