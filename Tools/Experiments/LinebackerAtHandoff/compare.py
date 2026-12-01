"""Compare complete fixed schedules or the first divergent play in each paired game."""

import argparse
import csv
import json
from collections import Counter
from pathlib import Path


def games(path):
    with path.open(encoding="utf-8-sig", newline="") as file:
        current = []
        for row in csv.DictReader(file, delimiter="\t"):
            if current and row["fixture"] != current[0]["fixture"]:
                yield current
                current = []
            current.append(row)
        if current:
            yield current


def compare_games(before, after):
    same = Counter()
    examples = {}
    differences = Counter()
    for original, trial in zip(games(before), games(after), strict=True):
        assert original[0]["fixture"] == trial[0]["fixture"]
        for old, new in zip(original, trial):
            # Club and read are explanatory fields. A difference in any field, even
            # a first-contact label, should be inspected before claiming matched games.
            if old != new:
                assert all(
                    old[k] == new[k]
                    for k in (
                        "fixture",
                        "q",
                        "seconds",
                        "offense",
                        "down",
                        "toGo",
                        "spot",
                    )
                )
                assert all(
                    old[k] == new[k]
                    for k in (
                        "runner",
                        "first",
                        "position",
                        "contact",
                        "escaped",
                        "ordinary",
                        "read",
                    )
                )
                assert (
                    new["ordinary"] == "true"
                    and new["position"] == "LB"
                    and new["escaped"] == "false"
                )
                assert int(new["contact"]) <= 0 and int(new["yards"]) < int(
                    old["yards"]
                )
                tag = (
                    "new loss"
                    if int(new["yards"]) < 0 <= int(old["yards"])
                    else "shorter gain or loss"
                )
                differences[tag] += 1
                examples.setdefault(tag, {"prior": old, "trial": new})
                break
            if old["kind"] == "run" and old["ordinary"] == "true":
                tag = (
                    "missed first tackle"
                    if old["escaped"] == "true"
                    else "held by line"
                    if old["position"] in ("DT", "EDGE")
                    else "unidentified first contact"
                    if not old["position"]
                    else "other"
                )
                same[tag] += 1
        else:
            assert len(original) == len(trial)
            differences["identical gamebooks"] += 1
    return {
        "first_changes": differences,
        "identical_preceding_control_plays": same,
        "named_examples": examples,
    }


def summarize(seasons):
    fields = (
        "games",
        "points",
        "rbCarries",
        "rbYards",
        "rbTwenty",
        "rbForty",
        "rbTouchdowns",
        "rbFumbles",
        "ordinaryWraps",
        "ordinaryEscapes",
        "ordinaryContactless",
    )
    total = {key: sum(r[key] for r in seasons) for key in fields}
    total["yards_per_rb_carry"] = round(total["rbYards"] / total["rbCarries"], 3)
    primary = Counter()
    all_loss = Counter()
    fits = Counter()
    finished = Counter()
    for report in seasons:
        all_loss.update(report["groups"]["all runs"]["lossFinishers"])
        primary.update(report["ordinaryStopsByPosition"])
        snaps = report["groups"]["RB / more than two to go"]
        fits.update(snaps["creditedLinebackerDepth"])
        finished.update(snaps["creditedLinebackerLossByDepth"])
    return {
        **total,
        "ordinary_stops": dict(primary),
        "all_named_losses": dict(all_loss),
        "credited_linebacker_losses_by_contact": {
            k: [finished[k], fits[k]] for k in ("-4", "-3", "-2", "-1", "0")
        },
        "top_rb_each_season": {
            r["seed"]: max(r["rushingLeaders"].items(), key=lambda p: p[1])
            for r in seasons
        },
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["seasons", "first-play"])
    parser.add_argument("original", type=Path)
    parser.add_argument("trial", type=Path)
    args = parser.parse_args()
    if args.mode == "first-play":
        output = compare_games(args.original, args.trial)
    else:
        load = lambda p: json.loads(p.read_text(encoding="utf-8-sig"))
        left, right = load(args.original), load(args.trial)
        assert [s["seed"] for s in left] == [s["seed"] for s in right]
        output = {
            "seeds": [s["seed"] for s in left],
            "original": summarize(left),
            "trial": summarize(right),
            "individual_calendars": [
                {"seed": a["seed"], "original": summarize([a]), "trial": summarize([b])}
                for a, b in zip(left, right, strict=True)
            ],
        }
    print(json.dumps(output, indent=2))


if __name__ == "__main__":
    main()
