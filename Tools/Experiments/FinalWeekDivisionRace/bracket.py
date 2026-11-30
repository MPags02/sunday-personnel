"""Check the postseason fixtures, their score and the home team for each seeded pairing."""
import json
from pathlib import Path
import sys


def check(career):
    weeks = career["weeks"]
    seeded = [[row["club"] for row in group[:7]] for group in weeks["19"]["fields"]]
    rounds = []
    survivors = set()
    for week in range(19,23):
        filed = [f for f in weeks["23"]["postseason"] if f["week"] == week]
        before = [f for f in weeks[str(week)]["postseason"] if f["week"] == week]
        assert [(f["id"],f["home"],f["away"]) for f in before] == [(f["id"],f["home"],f["away"]) for f in filed]
        assert len(filed) == [6,4,2,1][week-19] and all(f["homeScore"] != f["awayScore"] for f in filed)
        if week < 22:
            for field in seeded:
                ordered = field[1:] if week==19 else [i for i in field if i in survivors or week==20 and i==field[0]]
                expected = {(ordered[i],ordered[-1-i]) for i in range(len(ordered)//2)}
                real = {(f["home"],f["away"]) for f in filed if f["home"] in field}
                assert real == expected
        else:
            assert {filed[0]["home"],filed[0]["away"]} == survivors
        survivors = {f["home"] if f["homeScore"] > f["awayScore"] else f["away"] for f in filed}
        rounds.append(len(filed))
    return dict(rounds=rounds, champion=weeks["23"]["names"][survivors.pop()])


if __name__ == "__main__":
    print(json.dumps({p.parent.name: check(json.loads(p.read_text(encoding="utf8")))
                      for p in sorted(Path(sys.argv[1]).glob("career-*/study.json"))},indent=2))
