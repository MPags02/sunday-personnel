"""Advance an ordinary GM season or replay a copied pregame save with the supplied Windows engine."""
import argparse
from uuid import UUID
import json
from pathlib import Path
import runpy
import shutil
import sys

repo=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(repo/"Tools"))
from audit_simulation import read_career
engine=runpy.run_path(str(repo/"Windows/test-spring-bid-order.py"))["engine"]


def observe(send, game):
    plays=[]
    for event in game["events"]:
        drop=event.get("pass")
        if not drop or drop["result"] != "scrambled" or event["spot"] < 83:
            continue
        row={"id":event["id"],"offense":event["offenseID"],"passer":event["passerID"],"down":event["down"],
             "toGo":event["toGo"],"goal":100-event["spot"],"yards":event["yards"],"points":event["points"],
             "clock":[event["quarter"],event["seconds"]],"pressured":drop["pressured"],"tackle":event.get("tackle"),
             "slide":drop.get("scrambleSlide",False)}
        screen=send("view",screen="Film")
        film=next(r for r in screen["rows"] if r["key"]==str(event["id"]))
        row["film"]={k:film.get(k) for k in ("cells","detail","snapChart")}
        offense = event["offenseID"]
        views = [f"Box/{offense}/player/{event['passerID']}", f"Box/{offense}/stat/Rushing yards"]
        if row["tackle"]:
            defense = game["awayID"] if offense == game["homeID"] else game["homeID"]
            views.append(f"Box/{defense}/player/{row['tackle']['playerID']}")
        row["boxViews"] = {}
        for view in views:
            page = send("view",screen=view)
            snap = next(r for r in page["rows"] if r["key"]==str(event["id"]))
            row["boxViews"][view] = {"cells":snap["cells"], "chart":snap.get("snapChart",[])}
        plays.append(row)
    return plays


def fresh(executable,folder,seed,club):
    folder.mkdir(parents=True)
    report=[]
    with engine(executable, folder) as send:
        jobs=send("new",seed=seed)
        save=folder/(jobs["careerID"]+".career")
        send("job",key=str(club))
        for week in range(1,19):
            source=folder/"before-week.checkpoint"
            shutil.copyfile(save,source)
            send("week")
            state=read_career(save,include_history=False)
            game=state.get("latestGame",{})
            fixture=(game.get("playedFixture") or {}).get("scheduled",{})
            if fixture.get("week")!=week:
                continue
            send("load",key=save.stem)
            runs=observe(send,game)
            if runs:
                shutil.copyfile(source,folder/f"before-week-{week}.checkpoint")
            report.append({"week":week,"fixture":fixture["fixture"],"score":[game["homePoints"],game["awayPoints"]],
                           "runs":runs})
        send("seasonEnd")
        send("load",key=save.stem)
    (folder/"season.json").write_text(json.dumps(report,indent=2)+"\n")


def replay(executable,folder,checkpoint):
    folder.mkdir(parents=True)
    state=read_career(checkpoint,include_history=False)
    career=str(UUID(state["id"])).upper()
    save=folder/(career+".career")
    shutil.copyfile(checkpoint,save)
    with engine(executable,folder) as send:
        send("load",key=career)
        send("week")
        state=read_career(save,include_history=False)
        game=state["latestGame"]
        send("load",key=career)
        runs=observe(send,game)
    events=[{"id":p["id"],"down":p["down"],"toGo":p["toGo"],"spot":p["spot"],"q":p["quarter"],
             "seconds":p["seconds"],"yards":p["yards"],"points":p["points"],"passer":p.get("passerID"),
             "result":(p.get("pass") or {}).get("result")} for p in game["events"]]
    (folder/"replay.json").write_text(json.dumps({"score":[game["homePoints"],game["awayPoints"]],
                                                  "runs":runs,"events":events},indent=2)+"\n")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable",type=Path)
    parser.add_argument("folder",type=Path)
    parser.add_argument("--seed",type=int)
    parser.add_argument("--club",type=int)
    parser.add_argument("--pregame",type=Path)
    args=parser.parse_args()
    if args.pregame:
        replay(args.executable,args.folder,args.pregame)
    else:
        fresh(args.executable,args.folder,args.seed,args.club)
