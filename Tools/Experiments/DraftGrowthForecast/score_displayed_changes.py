"""Compare each growth range actually returned by the game with the same player's later skills."""
import argparse
from collections import Counter, defaultdict
import json
from math import floor
from pathlib import Path
import re

from compare import SKILLS


def bounds(label):
    if label == "Usually steady":
        return 0, 0
    around = re.fullmatch(r"Around ([+-]?\d+)", label)
    if around:
        return (int(around[1]),) * 2
    band = re.fullmatch(r"([+-]?\d+) to ([+-]?\d+)", label)
    if not band:
        raise ValueError(f"Unknown draft grade {label!r}")
    return int(band[1]), int(band[2])


def score(directory):
    cohort = json.loads((directory / "cohort.json").read_bytes())
    reports = json.loads((directory / "reports.json").read_bytes())
    players = {(p["name"], p["publicRank"]): p for p in cohort["players"]}
    assert len(players) == len(cohort["players"]) == 224
    measurements, unfinished = [], []
    for card in reports:
        player = players.get((card["name"], card["publicRank"]))
        if player is None or any(s["status"] != "activeOrAvailable" for s in player["springs"]):
            unfinished.append(card["name"])
            continue
        assert (card["position"], card["age"]) == (player["position"], player["age"])
        for rating in card["ratings"]:
            label = rating.get("twoYearChange")
            if label is None:
                assert "low" not in rating
                continue
            low, high = bounds(label)
            skill = SKILLS[rating["id"]]
            before = floor(player["entrySkills"][skill] + 0.5)
            after = floor(player["springs"][1]["skills"][skill] + 0.5)
            change = after - before
            result = "below" if change < low else "above" if change > high else "within"
            measurements.append(dict(name=card["name"], position=card["position"], rank=card["publicRank"],
                skill=rating["label"], attribute=skill, today=[rating["low"], rating["high"]],
                outlook=label, entry=before, afterTwoSeasons=after, change=change,
                seasonPositionSnaps=[s["positionSnaps"] for s in player["springs"]], result=result))
    assert measurements
    return dict(seed=cohort["seed"], draftYear=cohort["draftYear"], scouted=len(reports),
                unobserved=unfinished, measurements=measurements)


def summarize(rows):
    return dict(skills=len(rows), **Counter(r["result"] for r in rows))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("classes", type=Path, nargs="+")
    args = parser.parse_args()
    classes = [score(directory) for directory in args.classes]
    assert len({c["seed"] for c in classes}) == len(classes)
    by_skill = defaultdict(list)
    rows = [row for c in classes for row in c["measurements"]]
    for row in rows:
        by_skill[row["attribute"]].append(row)
    result = dict(total=summarize(rows), bySkill={s: summarize(values) for s, values in by_skill.items()},
                  classes=classes)
    args.output.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf8")
    print(result["total"])
