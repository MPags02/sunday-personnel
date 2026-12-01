"""Check every possible last-week W/L/T for the division, without assuming a scoring margin."""
from collections import Counter, defaultdict
from itertools import product
import json
from pathlib import Path
import sys


def outcomes(games, members):
    points = Counter()
    meetings = defaultdict(list)
    remaining = []
    for f in games:
        home, away = f["home"], f["away"]
        if home not in members and away not in members:
            continue
        if "homeScore" not in f:
            remaining.append((home, away))
            continue
        hs, aws = f["homeScore"], f["awayScore"]
        hp = 2 if hs > aws else 0 if hs < aws else 1
        points[home] += hp
        points[away] += 2 - hp
        meetings[home, away].append(hp)
        meetings[away, home].append(2 - hp)
    results = []
    for remaining_home_points in product((0,1,2), repeat=len(remaining)):
        totals = points.copy()
        record = {key: list(games) for key, games in meetings.items()}
        for (home,away), hp in zip(remaining, remaining_home_points):
            totals[home] += hp
            totals[away] += 2 - hp
            record.setdefault((home,away), []).append(hp)
            record.setdefault((away,home), []).append(2-hp)
        best = max(totals[i] for i in members)
        tied = [i for i in members if totals[i] == best]
        mini = {i: [value for j in tied if i != j for value in record.get((i,j), [])] for i in tied}
        if len(tied) > 1 and len({len(v) for v in mini.values()}) == 1 and all(mini.values()):
            best_head = max(sum(v) for v in mini.values())
            tied = [i for i in tied if sum(mini[i]) == best_head]
        # A tied mini-table may reach point differential. Carry everyone still eligible
        # through the proof because remaining margins cannot yet be known.
        results.append(tied)
    return results


def evaluate(path):
    career = json.loads(path.read_text(encoding="utf8"))
    week = career["weeks"]["18"]
    field = career["weeks"]["19"]["fields"]
    guaranteed = []
    for start in range(0,32,4):
        possibilities = outcomes(week["regular"], list(range(start,start+4)))
        eligible = set().union(*possibilities)
        if len(eligible) != 1:
            continue
        club, = eligible
        status = next(r["cells"][2] for r in week["fields"][club//16] if r["club"] == club)
        assert club in [r["club"] for r in field[club//16][:4]]
        guaranteed.append(dict(club=club, name=week["names"][club], current=status,
                               user=career["club"] == club, possibleBranches=len(possibilities)))
    return guaranteed


if __name__ == "__main__":
    for path in sorted(Path(sys.argv[1]).glob("career-*/study.json")):
        rows = evaluate(path)
        missed = [r for r in rows if not any(x in r["current"] for x in ("Clinched division","Clinched #1"))]
        print(path.parent.name, len(rows), missed)
