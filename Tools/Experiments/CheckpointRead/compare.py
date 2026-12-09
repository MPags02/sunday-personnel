"""Reconcile matched cold opens and summarize timing and memory deltas."""
from pathlib import Path
import json
from math import isfinite
from statistics import median
import sys


def read(path, label):
    row = json.loads(path.read_text())
    if row.get("label") != label or not isinstance(row.get("books"), int) or row["books"] <= 0:
        raise ValueError(f"Invalid identity or book count in {path}")
    for key in ("openSeconds", "readSeconds", "retainedBefore", "retainedAfter", "peakAtOpen"):
        value = row[key]
        if not isinstance(value, (int, float)) or not isfinite(value) or value <= 0:
            raise ValueError(f"Invalid {key} in {path}")
    if row["peakAtOpen"] < row["retainedAfter"]:
        raise ValueError(f"Invalid peak footprint in {path}")
    return row


def summarize(root):
    lines = [
        "# Career file-backed checkpoint read on Apple Silicon",
        "",
        "Each row compares four alternating paired opens of the same checkpoint in fresh processes.",
        "Read time covers three selected archived box scores after the career opens. Memory is in MiB.",
        "",
        "| Career age | Measure | Current read | File-backed option | Paired median change | Range of paired changes |",
        "| ---: | --- | ---: | ---: | ---: | ---: |",
    ]
    for age in (2, 30):
        pairs = [(read(root / f"{age}-ordinary-{pair}.json", "ordinary"),
                  read(root / f"{age}-mapped-{pair}.json", "mapped")) for pair in range(1, 5)]
        books = {row["books"] for pair in pairs for row in pair}
        if len(books) != 1:
            raise ValueError(f"The age-{age} opens returned different numbers of game books")
        for key, label, divisor, decimals in (
            ("openSeconds", "Cold open (s)", 1, 3),
            ("peakAtOpen", "Peak at open", 2**20, 2),
            ("retainedAfter", "Footprint after open", 2**20, 2),
            ("readSeconds", "Selected game books (s)", 1, 4),
        ):
            ordinary, mapped = [[row[key] / divisor for row in arm] for arm in zip(*pairs, strict=True)]
            delta = [new - old for old, new in zip(ordinary, mapped, strict=True)]
            fields = [median(ordinary), median(mapped), median(delta), min(delta), max(delta)]
            left, right, change, low, high = [f"{value:.{decimals}f}" for value in fields]
            lines.append(f"| {age} | {label} | {left} | {right} | {change} | {low} to {high} |")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    print(summarize(Path(sys.argv[1])), end="")
