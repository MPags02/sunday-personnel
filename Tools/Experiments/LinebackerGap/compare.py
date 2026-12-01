"""Check the first physical change after identical rendered events, whole game by whole game."""

import csv
import json
from collections import Counter, defaultdict
from pathlib import Path
import sys


def events(path):
    games = defaultdict(list)
    with Path(path).open(encoding="utf8", newline="") as source:
        for row in csv.DictReader(source, delimiter="\t"):
            games[row["fixture"]].append(row)
    return games


def compare(original, trial):
    before, after = events(original), events(trial)
    assert before.keys() == after.keys()
    counts, old_depth, examples = Counter(), Counter(), {}
    for fixture, gs in before.items():
        for a, b in zip(gs, after[fixture]):
            if a["physical"] == b["physical"]:
                if b["sealed"] == "true":
                    counts["same play after climber sealed"] += 1
                if a["front"] == "1":
                    counts["same front across at the mesh"] += 1
                if a["escaped"] == "true":
                    counts["same broken first tackle"] += 1
                if a["track"] == "Cutback":
                    counts["same cutback"] += 1
                continue
            assert (
                a["play"] == b["play"]
                and a["offense"] == b["offense"]
                and a["runner"] == b["runner"]
            ), (a, b)
            assert (
                b["sealed"] == "false"
                and b["linebacker"] == b["first"]
                and a["front"] != "1"
            ), (a, b)
            counts["different after linebacker won climb"] += 1
            if a["first"]:
                old_depth[(a["depth"] or "?")] += 1
            else:
                counts["previously no named contact"] += 1
            if b["escaped"] == "true":
                counts["first change was a broken tackle"] += 1
            kind = (
                "broken"
                if b["escaped"] == "true"
                else "loss"
                if int(b["gain"]) < 0
                else "recovered"
            )
            if kind not in examples:
                examples[kind] = {
                    f: b[f]
                    for f in (
                        "fixture",
                        "week",
                        "play",
                        "runner",
                        "climber",
                        "linebacker",
                        "track",
                        "gain",
                        "depth",
                        "finish",
                    )
                }
                examples[kind]["original"] = {
                    f: a[f] for f in ("gain", "first", "depth", "finish")
                }
            break
        else:
            assert len(gs) == len(after[fixture])
            counts["identical whole game"] += 1
    return {
        "games": len(before),
        "counts": counts,
        "existing_contact_spots_on_changes": old_depth,
        "first_examples": examples,
    }


if __name__ == "__main__":
    print(json.dumps(compare(*sys.argv[1:]), indent=2, ensure_ascii=False))
