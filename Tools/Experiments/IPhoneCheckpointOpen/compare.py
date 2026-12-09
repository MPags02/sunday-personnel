"""Compare one checkpoint opened from the iPhone shelf in fresh app processes."""

import json
from pathlib import Path
from statistics import median
import sys


def summarize(directory):
    reports = {}
    identities = set()
    processes = set()
    for pair in range(1, 4):
        for arm in ("baseline", "candidate"):
            path = directory / f"{pair}-{arm}.json"
            report = json.loads(path.read_text())
            assert report["completedSeasons"] == 30 and report["week"] == 1, path
            assert report["pid"] not in processes, path
            assert report["peakThroughOpen"] > report["peakBefore"] >= report["footprintBefore"] > 0, path
            assert report["peakThroughOpen"] >= report["footprintAfter"] > 0 and report["seconds"] > 0, path
            identities.add((report["year"], report["week"], report["completedSeasons"]))
            processes.add(report["pid"])
            reports[pair, arm] = report
    assert len(identities) == 1
    lines = [
        "# iPhone Simulator checkpoint open",
        "",
        "Three alternating pairs opened the same season-30 checkpoint from the Careers shelf.",
        "The peak is the app's physical memory high-water mark through the open.",
        "",
        "| Measure | Current | File-backed | Median paired change | Pair changes |",
        "| --- | ---: | ---: | ---: | --- |",
    ]
    for key, label, denominator, decimals in (
        ("seconds", "Open time (s)", 1, 3),
        ("peakThroughOpen", "Peak through open (MiB)", 2**20, 2),
        ("footprintAfter", "Footprint after open (MiB)", 2**20, 2),
        ("peakBefore", "Peak before open (MiB)", 2**20, 2),
    ):
        baseline = [reports[pair, "baseline"][key] / denominator for pair in range(1, 4)]
        candidate = [reports[pair, "candidate"][key] / denominator for pair in range(1, 4)]
        difference = [new - old for old, new in zip(baseline, candidate, strict=True)]
        change = ", ".join(f"{value:+.{decimals}f}" for value in difference)
        lines.append(f"| {label} | {median(baseline):.{decimals}f} | {median(candidate):.{decimals}f} | "
                     f"{median(difference):+.{decimals}f} | {change} |")
    return "\n".join(lines)


if __name__ == "__main__":
    print(summarize(Path(sys.argv[1])))
