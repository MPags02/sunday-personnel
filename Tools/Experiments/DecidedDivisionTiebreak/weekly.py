"""Audit both conferences from opening day through the field. Enumerate every late division outcome."""
from collections import Counter
import argparse
import json
from pathlib import Path
import tempfile

from division import outcomes
from week import engine, read_career


def run(exe, seed, offer):
    record = Counter()
    announced = []
    with tempfile.TemporaryDirectory() as directory, engine(exe,Path(directory)) as send:
        jobs = send("new",seed=seed)
        key = jobs["careerID"]
        send("job",key=jobs["rows"][offer]["key"])
        save = Path(directory) / (key+".career")
        weekly = {}
        for week in range(1,20):
            rows = [r for conf in range(2) for r in send("view",screen=f"Playoff picture/{conf}")["rows"]]
            weekly[week] = {r["key"]:r["cells"][2] for r in rows}
            if week == 19:
                break
            state = read_career(save,include_history=False)
            counts = Counter(t for f in state["schedule"] if "homeScore" in f for t in [f["away"],f["home"]])
            if len({counts[t] for t in range(32)}) > 1: record["weeksWithGamesInHand"] += 1
            by_division = {}
            if week >= 16:
                for start in range(0,32,4):
                    paths = outcomes(state["schedule"],list(range(start,start+4)))
                    by_division[start//4] = set().union(*paths)
                    record["divisionOutcomeBranches"] += len(paths)
                    if len(by_division[start//4]) >= 3: record["divisionsWithAtLeastThreePossibleChampions"] += 1
                    record["unresolvedTiesWithUnknownMargins"] += sum(len(choices)>1 for choices in paths)
            for row in rows:
                club = int(row["key"])
                status = row["cells"][2]
                if status.startswith(("Clinched","Eliminated")):
                    announced.append((week, club, status))
                if week>=16 and status.startswith(("Clinched division","Clinched #1")):
                    assert by_division[club//4] == {club}, (seed,week,club,by_division[club//4])
                    record["provedDivisionOrByeStatuses"] += 1
            send("week")
        seeds = {int(r["key"]):i+1 for c in range(2) for i,r in enumerate(send("view",screen=f"Playoff picture/{c}")["rows"][:7])}
        for week, club, status in announced:
            eventual = seeds.get(club,99)
            if status.startswith("Clinched #1"): assert eventual==1
            elif status.startswith("Clinched division"): assert eventual<=4
            elif status.startswith("Eliminated"): assert eventual==99
            else: assert eventual<=7
        record["clinchOrEliminationStatusesCheckedAgainstFinalField"] = len(announced)
        return dict(counts=record, weeks=weekly)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine",type=Path)
    p.add_argument("seed",type=int)
    p.add_argument("offer",type=int,nargs="?",default=0)
    a=p.parse_args()
    print(json.dumps(run(a.engine,a.seed,a.offer)))
