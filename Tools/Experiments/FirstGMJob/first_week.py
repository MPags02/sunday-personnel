"""Read the same standard front-office screens on the first day and after a league season."""
import argparse
import json
from pathlib import Path
import runpy
import sys
from time import monotonic

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "Tools"))
from audit_simulation import advance_offseason, read_career

engine = runpy.run_path(str(root / "Windows/test-spring-bid-order.py"))["engine"]


def inspect_week_one(send, state):
    roster = send("view", screen="Roster")["rows"]
    agents = send("view", screen="Free agents")["rows"]
    history = send("view", screen="History")["rows"]
    def dated(row):
        return any("regular season" in fact for fact in row.get("reports", {}).get("seasonStats", []))
    def summary(row):
        return dict(cells=row["cells"], stats=row.get("reports", {}).get("seasonStats", []),
                    publicGrade=row["card"]["grade"], heading=row["detail"].splitlines()[:4])
    def group(rows):
        experienced_age = [r for r in rows if r["card"]["age"] >= 27]
        return dict(count=len(rows), aged27Plus=len(experienced_age), withSeasonStats=sum(map(dated, rows)),
                    aged27PlusWithSeasonStats=sum(map(dated, experienced_age)))
    return dict(year=state["year"], club=state["clubs"][state["userClub"]]["name"], roster=group(roster), market=group(agents),
                examples=[summary(r) for r in [next(r for r in roster if r["cells"][1]=="QB1"),
                     next(r for r in roster if r["cells"][1]=="OT1"), max(agents,key=lambda r:r["card"]["age"])]],
                leagueHistory=[r["cells"] for r in history], savedCompletedYears=[h["year"] for h in state["history"]])


def play(exe, output, seed, offer):
    path = output / str(seed)
    path.mkdir(parents=True)
    with engine(exe, path) as send:
        start = monotonic()
        jobs = send("new", seed=seed)
        new_seconds = monotonic()-start
        openings=[]
        for job in jobs["rows"]:
            details=send("view", screen="Interview/"+job["key"])
            offer_text=next(row["detail"] for row in details["rows"] if row["key"]=="offer")
            openings.append(dict(club=job["cells"][0],cells=job["cells"], offer=offer_text))
        career=jobs["careerID"]
        save=path/(career+".career")
        send("job",key=jobs["rows"][offer]["key"])
        send("load",key=career)
        initial=inspect_week_one(send,read_career(save))
        size=save.stat().st_size
        start=monotonic()
        send("seasonEnd")
        advance_offseason(send,career,jobs["year"])
        elapsed=monotonic()-start
        following=inspect_week_one(send,read_career(save))
    result=dict(seed=seed, initialOffer=offer, vacancies=openings, before=initial, nextYear=following,
                secondsToNew=round(new_seconds,2), secondsToPlayThrough=round(elapsed,2),
                originalBytes=size, afterOneSeasonBytes=save.stat().st_size)
    (path/"incoming-gm.json").write_text(json.dumps(result,indent=2,ensure_ascii=False)+"\n",encoding="utf8")
    print(seed,initial["roster"],following["roster"], len(initial["leagueHistory"]),len(following["leagueHistory"]),flush=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine",type=Path)
    parser.add_argument("output",type=Path)
    parser.add_argument("seed",type=int)
    parser.add_argument("offer",type=int,choices=(0,1,2))
    args=parser.parse_args()
    play(args.engine.resolve(),args.output.resolve(),args.seed,args.offer)
