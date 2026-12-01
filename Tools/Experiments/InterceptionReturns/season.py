"""Play one signed Windows season and reconcile the return, field position and individual NFL-style box."""
from collections import Counter
import argparse
import json
from pathlib import Path
import runpy
import sys

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/"Tools"))
from audit_simulation import read_career
engine=runpy.run_path(str(ROOT/"Windows/test-spring-bid-order.py"))["engine"]

def season(exe,folder,seed):
    folder.mkdir(parents=True)
    observed, games, box_checks = [],set(),0
    with engine(exe.resolve(),folder.resolve()) as send:
        offers=send("new",seed=seed)
        key=offers["careerID"]
        send("job",key=offers["rows"][0]["key"])
        save=folder/(key+".career")
        for week in range(1,19):
            send("week")
            c=read_career(save,include_history=False)
            book=c.get("latestGame",{})
            fixture=book.get("playedFixture",{}).get("scheduled",{})
            if fixture.get("week")!=week or fixture["fixture"] in games:continue
            games.add(fixture["fixture"])
            people={p["id"]:p for t in c["clubs"] for p in t["players"]}
            yards, touchdowns=Counter(),Counter()
            picks=[(i,p) for i,p in enumerate(book["events"]) if p["kind"]=="interception"]
            if picks:
                film={r["key"]:r for r in send("view",screen="Film")["rows"]}
            for i,p in picks:
                who=p["defenderID"]; actor=people[who]
                assert who in p["defensiveUnit"]
                defense=book["awayID"] if p["offenseID"]==book["homeID"] else book["homeID"]
                rv=p.get("returnYards",0)
                td=p.get("scoringTeam")==defense and p["points"]>=6
                if p.get("returnerID") is not None:assert p["returnerID"]==who
                air=p["pass"].get("targetAirYards")
                start=None if air is None else max(0,min(100,100-p["spot"]-air))
                nxt=book["events"][i+1] if i+1<len(book["events"]) else None
                changed=None
                if not td and nxt and nxt["quarter"]==p["quarter"] and start is not None:
                    changed=nxt["spot"]
                    assert nxt["offenseID"]==defense and nxt["down"]==1
                    assert changed==(20 if start==0 else start+rv),(start,rv,changed,p)
                yards[who]+=rv
                touchdowns[who]+=int(td)
                row=film[str(p["id"])]
                box=send("view",screen=f"Box/{defense}/player/{who}")
                assert str(p["id"]) in {r["key"] for r in box["rows"]}
                defensive_club = next(t["name"] for t in c["clubs"] if t["id"]==defense)
                observed.append({"week":week,"fixture":fixture["fixture"],"play":p["id"],"quarter":p["quarter"],
                                 "seconds":p["seconds"],"defender":actor["name"],"position":actor["position"],
                                 "defending_club":defensive_club,
                                 "spot_from_defensive_goal":start,"return":rv,"touchdown":td,"next_spot":changed,
                                 "film":row["cells"]})
            for who in yards:
                line=book["players"][str(who)].get("returnBreakdown",{}).get("interceptions",{})
                assert line.get("yards",0)==yards[who] and line.get("touchdowns",0)==touchdowns[who]
                box_checks+=1
        send("load",key=key)
        assert len(games)==17
    return {"seed":seed,"games":len(games),"defender_game_lines_checked":box_checks,"plays":observed}

if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine",type=Path)
    cli.add_argument("fresh",type=Path)
    cli.add_argument("seed",type=int)
    a=cli.parse_args()
    print(json.dumps(season(a.engine,a.fresh,a.seed),indent=2))
