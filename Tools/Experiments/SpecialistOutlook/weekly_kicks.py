"""Replay a real camp decision and chart every kick in the club's 17 regular-season games."""
import argparse
from collections import Counter
import json
from pathlib import Path
import shutil

from record import read_career, session


def run(engine, source, dest, pid, start):
    state = read_career(source,include_history=False)
    dest.mkdir(parents=True,exist_ok=False)
    save = dest / (state["id"]+".career")
    shutil.copyfile(source,save)
    events = []
    team = state["userClub"]
    with session(engine,dest,state["id"]) as send:
        camp = send("view",screen="Cutdown")
        player = next(r for r in camp["rows"] if r["key"] == str(pid))
        print("Camp",player["cells"],flush=True)
        if start and player["cells"][2] != "Keep":
            send("protect",key=str(pid),screen="Cutdown")
        send("camp")
        send("next")
        if start:
            row = next(r for r in send("view",screen="Roster")["rows"] if r["key"] == str(pid))
            while any(a["code"] == "raise" for a in row.get("actions",[])):
                page = send("raise",key=str(pid),screen="Roster")
                row = next(r for r in page["rows"] if r["key"] == str(pid))
            print("Actual selected depth",row["cells"],flush=True)
        for week in range(1,19):
            send("week")
            active = read_career(save,include_history=False)
            fixture = next((g for g in active["schedule"] if g["week"]==week and team in (g["home"],g["away"])),None)
            if not fixture: continue
            game = active["latestGame"]
            assert (fixture["home"],fixture["away"]) == (game["homeID"],game["awayID"])
            names = {p["id"]:p["name"] for club in active["clubs"] for p in club["players"]}
            for p in game["events"]:
                if p["offenseID"]!=team or p["kind"] not in ("fieldGoal","missedKick","punt"): continue
                id_ = p["carrierID"]
                kick = {"week":week,"play":p["id"],"kind":p["kind"],"id":id_,"name":names.get(id_),
                        "spot":p["spot"],"yards":p["yards"],"opponent":fixture["home"] if fixture["away"]==team else fixture["away"]}
                if p["kind"]=="punt":
                    chart = p.get("puntChart") or {}
                    muff = chart.get("muff")
                    if muff:
                        receiving = 20 if muff["looseSpot"]==0 and not muff["lost"] else muff["looseSpot"]+muff["advance"]
                    else:
                        landing = 100-p["spot"]-p["yards"]
                        receiving = 20 if landing<=0 else landing+p.get("returnYards",0)
                    kick.update(receivingStart=receiving,net=100-p["spot"]-receiving,
                                targetFromGoal=chart.get("targetFromGoal"),aim=(chart.get("placement") or {}).get("aim"))
                else:
                    kick["distance"]=117-p["spot"]
                events.append(kick)
        final = read_career(save,include_history=False)
        lines = final.get("teamStatistics",{}).get(str(team),{})
        for id_ in {p["id"] for p in events}:
            ps=[p for p in events if p["id"]==id_]
            line=lines[str(id_)]
            assert line.get("fieldGoalAttempts",0)==sum(p["kind"]!="punt" for p in ps)
            assert line.get("fieldGoals",0)==sum(p["kind"]=="fieldGoal" for p in ps)
            assert (line.get("punting") or {}).get("punts",0)==sum(p["kind"]=="punt" for p in ps)
    (dest/"kicks.json").write_text(json.dumps(events,ensure_ascii=False)+"\n",encoding="utf8")
    for id_ in sorted({p["id"] for p in events}|{pid}):
        ps = [p for p in events if p["id"]==id_]
        print(id_,ps[0]["name"] if ps else "no attempts",Counter(p["kind"] for p in ps))
        for long in (False,True):
            kicks = [p for p in ps if p["kind"]!="punt" and (p["distance"]>=50)==long]
            punts = [p for p in ps if p["kind"]=="punt" and (p["spot"]>=50)==long]
            print("50+ FG" if long else "under 50 FG",sum(p["kind"]=="fieldGoal" for p in kicks),"/",len(kicks),
                  "opponent territory punts" if long else "own territory punts",len(punts),
                  "inside 20",sum(p["receivingStart"]<20 for p in punts))


if __name__ == "__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    for flag in ("engine","camp_file","empty_output"): cli.add_argument(flag,type=Path)
    cli.add_argument("player_id",type=int)
    cli.add_argument("--start",action="store_true")
    a=cli.parse_args()
    run(a.engine.resolve(),a.camp_file.resolve(),a.empty_output.resolve(),a.player_id,a.start)
