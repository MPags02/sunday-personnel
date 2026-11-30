import json
from pathlib import Path
import sys


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def summarize(folder):
    before = load(folder / "box-before-private.json")
    after = load(folder / "box-after-private.json")
    rounds = load(folder / "brackets-before.json")
    seasons = {}
    for name, books in after.items():
        old = before[name]
        assert len(books) == len(old) == 13
        assert [(r["fixture"],r["matchup"]) for r in books] == [(r["fixture"],r["matchup"]) for r in old]
        seasons[name] = dict(before=sum(r["canOpen"] for r in old), after=sum(r["canOpen"] for r in books),
                             playerLines=sum(r["playerLines"] for r in books),
                             teamStats=sum(r["teamTotals"] for r in books), **rounds[name])
    case = "career-91327-0"
    first = next(r for r in after[case] if r["fixture"] == 272)
    return dict(seasons=seasons, PortUnion=dict(before=before[case][0],after=first),
                legacy=load(folder/"boxes-legacy.json"), upcoming=load(folder/"boxes-upcoming.json"))


if __name__ == "__main__":
    print(json.dumps(summarize(Path(sys.argv[1])),indent=2))
