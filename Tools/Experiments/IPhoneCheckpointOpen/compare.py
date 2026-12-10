"""Compare one checkpoint opened from the iPhone shelf in fresh app processes."""

import json
from pathlib import Path
from statistics import median
import sys


def summarize(directory):
    revisions = dict(line.split() for line in (directory / "revisions.txt").read_text().splitlines())
    expected = revisions["fixture"]
    reports = {}
    identities = set()
    processes = set()
    for pair in range(1, 4):
        for arm in ("baseline", "candidate"):
            path = directory / f"{pair}-{arm}.json"
            report = json.loads(path.read_text())
            assert report["completedSeasons"] == 30 and report["week"] == 1, path
            assert report["checkpointDigest"] == expected, path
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
        "The app verified the installed checkpoint digest before starting the timer.",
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


def extract(directory, expected):
    reports = []
    for item in directory.rglob("*"):
        if not item.is_file() or item.stat().st_size > 65_536:
            continue
        try:
            contents = json.loads(item.read_text())
        except (ValueError, UnicodeError):
            continue
        if isinstance(contents, dict) and "checkpointDigest" in contents:
            reports.append(contents)
    if len(reports) != 1 or reports[0]["checkpointDigest"] != expected:
        raise ValueError(f"Expected one checkpoint result with the fixture digest, found {len(reports)}")
    return json.dumps(reports[0], sort_keys=True)


if __name__ == "__main__":
    command, directory, *parameters = sys.argv[1:]
    if command == "extract":
        print(extract(Path(directory), *parameters))
    elif command == "summarize":
        print(summarize(Path(directory)))
    else:
        raise ValueError(command)
