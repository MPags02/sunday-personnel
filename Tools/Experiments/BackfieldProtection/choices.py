"""Scout two mid-round backs, draft either from the identical pick and record actual pickups."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import shutil
import sys

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import advance_market, pickable, read_career, session


def dump(path,data):
    path.write_text(json.dumps(data,ensure_ascii=False,indent=2)+"\n",encoding="utf8")


def find(page,key):
    return next(r for r in page["rows"] if r["key"]==key)


def start(engine,dest,seed,protection):
    dest.mkdir(parents=True,exist_ok=False)
    folder=dest/"office"
    folder.mkdir()
    with session(engine,folder) as send:
        jobs=send("new",seed=seed)
        identity=jobs["careerID"]
        save=folder/(identity+".career")
        send("job",key=jobs["rows"][0]["key"])
        page=send("view",screen="Scouting")
        backs=[r for r in page["rows"] if r.get("scouting",{}).get("position")=="RB"]
        # Ahead of the draft, choose two in each public rank tier so the actual
        # subsequent board decides which two alternatives survive.
        wanted=sorted(backs,key=lambda r:abs(r["scouting"]["rank"]-135))[:4]
        reports={}
        for row in wanted:
            key=row["key"]
            roles=[t["name"] for t in row["scouting"]["roles"]]
            if protection:
                page=send("boardRole",key=key,screen="Scouting",option="Backfield protection")
                assert find(page,key)["scouting"]["brief"]["takeaway"] in (
                    "No film study yet.","No college pickups to evaluate.")
                roles=["Backfield protection"]
            options=[("film",name) for name in roles] + [("interview",None),("workout",None)]
            for code,role in options:
                def offered(record):
                    return any(a["code"]==code and (not role or a.get("option")==role) for a in record.get("actions",[]))
                if not offered(find(page,key)):
                    send("week")
                    page=send("view",screen="Scouting")
                if offered(find(page,key)):
                    fields={"key":key,"screen":"Scouting"}
                    if role:fields["option"]=role
                    page=send(code,**fields)
            reports[key]=find(page,key)["scouting"]
        send("seasonEnd")
        advance_market(send)
        board=send("draft")
        while board.get("phase")=="Draft":
            pool=pickable(board)
            selected=[r for r in pool if r["key"] in reports]
            if int(re.search(r"Round (\d+)",board["subtitle"]).group(1))>=4 and len(selected)>=2: break
            pick=next(r for r in pool if r["scouting"]["position"] in ("OT","CB","WR","LB"))
            board=send("pick",key=pick["key"],screen="Scouting")
        assert len(selected)>=2, (seed,len(selected))
        available=[r for r in selected if r["scouting"].get("visits")]
        assert len(available)>=2
        pair=(available[0],available[-1])
        data=read_career(save,include_history=False)
        club=data["clubs"][data["userClub"]]
        dump(dest/"choices.json",{"seed":seed,"club":club["name"],"clubID":club["id"],"clock":board["subtitle"],
             "prospectsOnInitialBoard":len(backs),"initialRBRoles":dict(Counter(n["name"] for p in backs for n in p["scouting"]["roles"])),
             "reports":reports,"alternatives":[{"id":p["key"],"name":p["scouting"]["name"],"rank":p["scouting"]["rank"]} for p in pair]})
        print("On clock",seed,club["name"],board["subtitle"],[(r["scouting"]["name"],r["scouting"]["rank"]) for r in pair],flush=True)
    shutil.copyfile(save,dest/"on-clock.career")


def fork(engine,dest,choice):
    data=json.loads((dest/"choices.json").read_text(encoding="utf8"))
    player=data["alternatives"][choice]
    key=player["id"]
    club=data["clubID"]
    source=dest/"on-clock.career"
    identity=read_career(source,include_history=False)["id"]
    folder=dest/("choice-"+str(choice))
    folder.mkdir()
    save=folder/(identity+".career")
    shutil.copyfile(source,save)
    with session(engine,folder,identity) as send:
        board=send("pick",key=key,screen="Scouting")
        while board.get("phase")=="Draft":
            pool=pickable(board)
            pick=next((r for r in pool if r["scouting"]["position"] in ("OT","CB","WR","LB")),pool[0])
            board=send("pick",key=pick["key"],screen="Scouting")
        camp=send("finishPreseason")
        row=find(camp,key)
        camp_status=row["cells"][2]
        if camp_status!="Keep":send("protect",key=key,screen="Cutdown")
        send("camp")
        send("next")
        row=find(send("view",screen="Roster"),key)
        default=row["cells"][1]
        while any(a["code"]=="raise" for a in row.get("actions",[])):
            row=find(send("raise",key=key,screen="Roster"),key)
        opening={"room":row["cells"],"default":default,"camp":camp_status,"clubRead":row["detail"],"draft":row["reports"].get("draft")}
    # Restart to check the actual manually agreed depth chart.
    games=[]
    with session(engine,folder,identity) as send:
        assert find(send("view",screen="Roster"),key)["cells"][1]==opening["room"][1]
        for week in range(1,19):
            send("week")
            state=read_career(save,include_history=False)
            fixture=next((g for g in state["schedule"] if g["week"]==week and club in (g["away"],g["home"])),None)
            if not fixture:continue
            game=state["latestGame"]
            assert (game["homeID"],game["awayID"])==(fixture["home"],fixture["away"])
            names={p["id"]:p["name"] for t in state["clubs"] for p in t["players"]}
            plays=[]
            for event in game["events"]:
                if event["offenseID"]!=club:continue
                throw=event.get("pass") or {}
                pick=throw.get("pickup")
                if not pick or pick["playerID"]!=int(key):continue
                rush=pick.get("opponentID")
                plays.append({"week":week,"id":event["id"],"down":event["down"],"distance":event["toGo"],
                              "spot":event["spot"],"kind":event["kind"],"rushName":names.get(rush),"pickup":pick,
                              "passer":names.get(event.get("passerID"))})
            games.append({"week":week,"opponent":fixture["away"] if club==fixture["home"] else fixture["home"],"pickups":plays})
        final=read_career(save,include_history=False)
        line=final.get("teamStatistics",{}).get(str(club),{}).get(key,{})
        sets=(line.get("film") or {}).get("assignments",{}).get("pickups",{})
        tape=[p for g in games for p in g["pickups"]]
        assert len(games)==17
        assert len(tape)==sets.get("sets",0) and sum(p["pickup"]["madeContact"] for p in tape)==sets.get("contacts",0)
        pro_file=find(send("view",screen="Roster"),key)
        output={"player":player,"club":data["club"],"opening":opening,"work":{k:line[k] for k in
                ("snaps","specialSnaps","rushes","rushYards","targets","catches","receivingYards") if k in line},
                "pickups":sets,"weekly":games,"professionalOriginal":pro_file["reports"].get("draft"),
                "rookieRoleCheck":pro_file["reports"].get("draftOverview"),"onCard":pro_file["detail"]}
        dump(dest/f"choice-{choice}.json",output)
        print(player["name"],"opened",default,"->",opening["room"][1],"sets",sets,flush=True)


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine",type=Path)
    cli.add_argument("directory",type=Path)
    cli.add_argument("--seed",type=int)
    cli.add_argument("--choice",type=int,choices=[0,1])
    cli.add_argument("--protection",action="store_true")
    a=cli.parse_args()
    if a.choice is None:
        assert a.seed is not None
        start(a.engine.resolve(),a.directory.resolve(),a.seed,a.protection)
    else:
        fork(a.engine.resolve(),a.directory.resolve(),a.choice)
