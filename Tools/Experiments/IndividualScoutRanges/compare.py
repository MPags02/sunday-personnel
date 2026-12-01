"""Pair exactly the same filed public ratings with and without the positional prior."""
import argparse
from collections import defaultdict
import csv
import json
from pathlib import Path
from statistics import mean


def summarize(records):
    def average(values): return round(mean(values), 4)
    return {"n": len(records), "bias": average(x[0] for x in records), "mae": average(abs(x[0]) for x in records),
            "belowRange": sum(x[1] for x in records), "aboveRange": sum(x[2] for x in records),
            "meanWidth": average(x[3] for x in records)}


def compare(old, new):
    groups = defaultdict(lambda: [[], []])
    changed, rows, unaffected = 0, 0, 0
    with old.open(encoding="utf8") as a, new.open(encoding="utf8") as b:
        for original, candidate in zip(csv.DictReader(a, delimiter="\t"), csv.DictReader(b, delimiter="\t"), strict=True):
            assert all(candidate[k] == v for k, v in original.items() if k not in ("low", "high"))
            rows += 1
            position, study = original["position"], original["study"]
            role = original["role"]
            measured = (position in ("OT", "OG", "C") and role == "Movement blocker") or (position == "DT" and role == "Pass rusher")
            relevant = measured and original["skill"] == "1" and study in ("Film only", "All three")
            if not relevant or not int(original["reps"]):
                assert candidate == original
                unaffected += 1
                continue
            changed += (candidate != original)
            truth, grade, reps = float(original["truth"]), int(original["grade"]), int(original["reps"])
            labels = [(position, study, "All"), ("All line", study, "All")]
            if reps <= 30: labels.extend([(position, study, "1-30 reps"), ("All line", study, "1-30 reps")])
            if reps >= 150: labels.append(("All line", study, "150+ reps"))
            if truth >= grade + 3:
                labels.extend([(pos, study, "18+ above usual movement for grade") for pos in (position, "All line")])
            if truth <= grade - 27:
                labels.extend([(pos, study, "12+ below usual movement for grade") for pos in (position, "All line")])
            for i, item in enumerate((original, candidate)):
                low, high = int(item["low"]), int(item["high"])
                value = ((low + high) / 2 - truth, truth < low, truth > high, high - low)
                for group in labels: groups[group][i].append(value)
    return {"filedRatingsCompared": rows, "unaffectedControls": unaffected, "bandsChanged": changed,
            "groups": {" | ".join(key): {"original":summarize(before), "candidate":summarize(after)}
                       for key, (before, after) in sorted(groups.items())}}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for field in ("original", "candidate", "output"): cli.add_argument(field, type=Path)
    args = cli.parse_args()
    args.output.write_text(json.dumps(compare(args.original, args.candidate), indent=2) + "\n", encoding="utf8")
