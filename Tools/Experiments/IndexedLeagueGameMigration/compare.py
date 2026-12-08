"""Compare exact V9 writers on the same checkpoint and report paired differences."""
import hashlib
import json
from pathlib import Path
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory

CAREER_ID = "00000000-0000-4000-8000-000000000444"
ARMS = ("serial", "parallel")
SAMPLES = 4
MIB = 1024 ** 2


def measure(root, age):
    checkpoints = root / "checkpoints"
    subprocess.run([root / "released/probe", "prepare", checkpoints, str(age)], check=True)
    source = checkpoints / str(age) / f"{CAREER_ID}.career"
    with source.open("rb") as save:
        print(f"\nOriginal career SHA-256 {hashlib.file_digest(save, 'sha256').hexdigest()}.\n")

    results = {arm: [] for arm in ARMS}
    for trial in range(SAMPLES):
        order = ARMS if trial % 2 == 0 else tuple(reversed(ARMS))
        for arm in order:
            with TemporaryDirectory(prefix=f"filing-{age}-{arm}-", dir=root) as output:
                args = [root / arm / "probe", "compare", source, output, str(age), arm]
                sample = json.loads(subprocess.check_output(args))
                assert (sample["arm"], sample["age"]) == (arm, age)
                assert len(sample["pageDigests"]) == age
                assert sample["firstSavePeakRSSBytes"] >= sample["openPeakRSSBytes"] > 0
                results[arm].append(sample)
                print(json.dumps(sample, sort_keys=True), flush=True)

    reference = results["serial"][0]["pageDigests"]
    assert all(sample["pageDigests"] == reference for series in results.values() for sample in series)
    print(f"\nAll {age} indexed game pages have identical SHA-256 across all matched saves.\n")
    print("| Measure | Serial median | Two-worker median | Paired change |")
    print("| --- | ---: | ---: | ---: |")
    measures = [
        ("First save (s)", "firstSaveSeconds", 1),
        ("Peak RSS after resume (MiB)", "openPeakRSSBytes", MIB),
        ("Peak RSS through first save (MiB)", "firstSavePeakRSSBytes", MIB),
        ("Cached save (s)", "cachedSaveSeconds", 1),
        ("Complete save size (MiB)", "savedBytes", MIB),
    ]
    for label, key, scale in measures:
        serial, parallel = ([sample[key] / scale for sample in results[arm]] for arm in ARMS)
        delta = median(new - prior for prior, new in zip(serial, parallel))
        print(f"| {label} | {median(serial):.3f} | {median(parallel):.3f} | {delta:+.3f} |")


if __name__ == "__main__":
    measure(Path(sys.argv[1]), int(sys.argv[2]))
