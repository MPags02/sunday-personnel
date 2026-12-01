"""Collect the weekly labels and late W/L/T controls on the paired real schedules."""
from collections import Counter
import json
from pathlib import Path
import sys


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def compare(folder):
    totals = Counter()
    seasons = {}
    for case in sorted(folder.glob("career-*/study.json")):
        schedule = load(case)
        seed = schedule["seed"]
        before = load(folder/f"weeks-original-{seed}.json")
        after = load(folder/f"weeks-candidate-{seed}.json")
        names = schedule["weeks"]["19"]["names"]
        diffs = []
        for week, rows in before["weeks"].items():
            for club, old in rows.items():
                new = after["weeks"][week][club]
                if old != new:
                    assert new.startswith("Clinched division") and not old.startswith("Clinched #1")
                    diffs.append(dict(week=int(week),club=names[int(club)],before=old,after=new))
        assert after["weeks"]["19"] == before["weeks"]["19"]
        actual = schedule["weeks"]["19"]["regular"]
        tied = sum(g["homeScore"] == g["awayScore"] for g in actual)
        counts = after["counts"]
        totals.update(counts)
        totals["actualTiedRegularSeasonGames"] += tied
        cases = load(folder/f"division-after-{case.parent.name}.json")
        assert all(row["credited"] for row in cases)
        totals["decidedFinalWeekDivisions"] += len(cases)
        totals["weeklyLabelsChanged"] += len(diffs)
        seasons[str(seed)] = dict(offer=schedule["offer"],changed=diffs,checks=counts,
                                  tiedRegularSeasonGames=tied, settledDivisionsEnteringWeek18=len(cases))
    assert len(seasons) == 6
    return dict(totals=totals, seasons=seasons)


if __name__ == "__main__":
    print(json.dumps(compare(Path(sys.argv[1])),indent=2))
