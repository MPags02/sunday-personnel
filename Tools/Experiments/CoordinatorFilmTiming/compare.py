"""Summarize all coordinator review and retention timings after full state parity."""

from math import isfinite
from pathlib import Path
from statistics import median
import sys


def summarize(root):
    lines = [
        "# Coordinator review and opening retention",
        "",
        "Four alternating pairs ran on the same pre-retention checkpoint at each age.",
        "Each control and candidate reached the same complete career after retention.",
        "",
        "| Season | Action | Current (s) | Shared read (s) | Median paired change (s) | Pair changes (s) |",
        "| ---: | --- | ---: | ---: | ---: | --- |",
    ]
    for age in (1, 30):
        cases = {}
        for pair in range(1, 5):
            assert (root / f"{age}-{pair}-parity.txt").read_text().strip() == "Complete post-retention careers matched."
            for arm in ("baseline", "candidate"):
                rows = [line.split(",") for line in (root / f"{age}-{pair}-{arm}.txt").read_text().splitlines()]
                times = {label: float(value) for label, value in rows}
                assert len(rows) == 2 and set(times) == {"OFFICE", "RETENTION"}
                assert 0 < times["OFFICE"] <= times["RETENTION"] and isfinite(times["RETENTION"])
                cases[pair, arm] = times
        for key, action in (("OFFICE", "Staff review"), ("RETENTION", "Open retention")):
            baseline = [cases[pair, "baseline"][key] for pair in range(1, 5)]
            candidate = [cases[pair, "candidate"][key] for pair in range(1, 5)]
            delta = [new - old for old, new in zip(baseline, candidate, strict=True)]
            differences = ", ".join(f"{x:+.4f}" for x in delta)
            lines.append(f"| {age} | {action} | {median(baseline):.4f} | {median(candidate):.4f} | "
                         f"{median(delta):+.4f} | {differences} |")
    return "\n".join(lines)


if __name__ == "__main__":
    print(summarize(Path(sys.argv[1])))
