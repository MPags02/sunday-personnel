"""Compare a GM's corner depth decision in normal Windows games and reconcile full-season interceptions."""
from collections import Counter
from pathlib import Path
import argparse
import json
import runpy
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career
engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def play(executable, folder, club, promote):
    folder.mkdir(parents=True)
    with engine(executable, folder) as send:
        jobs = send("new", seed=51272)
        key = jobs["careerID"]
        send("job", key=str(club))
        path = folder / (key + ".career")
        def state():
            return read_career(path, include_history=False)
        def cards():
            return {int(r["key"]): r for r in send("view", screen="Roster")["rows"]}
        opening = state()
        people = opening["market"]["freeAgents"] + [p for t in opening["clubs"] for p in t["players"]]
        positions = {p["id"]: p["position"] for p in people}
        names = {p["id"]: p["name"] for p in people}
        scout = cards()
        pair = [p for p in opening["clubs"][club]["players"] if p["position"] == "CB"][:2]
        ids = [p["id"] for p in pair]
        if promote:
            assert any(a["code"] == "raise" for a in scout[ids[1]]["actions"])
            send("raise", screen="Roster", key=str(ids[1]))
            send("load", key=key)
        club_name = opening["clubs"][club]["name"]
        weekly, picks = [], []
        for week in range(1, 19):
            send("week")
            live = state()
            game = live.get("latestGame")
            if not game or game["playedFixture"]["scheduled"]["week"] != week:
                continue
            opponent = next(t for t in [game["homeID"], game["awayID"]] if t != club)
            plays = [p for p in game["events"] if p["offenseID"] == opponent and p.get("pass")]
            lines = game["players"]
            def named(pid):
                return {str(k): v for k, v in lines.get(str(pid), {}).items() if k in
                        ["passBreakups", "interceptionsMade", "takeaways", "snaps", "defensiveSnaps"]}
            match = dict(week=week, opponent=live["clubs"][opponent]["name"],
                         offense=live["clubs"][opponent]["plan"]["offense"],
                         opponentPassYards=sum(p["yards"] for p in plays if p["pass"]["result"]=="caught"),
                         picked=sum(p["pass"]["result"]=="intercepted" for p in plays),
                         allowedTD=sum(p["points"]>=6 and p.get("scoringTeam")==opponent for p in plays),
                         cornerLines={names[pid]:named(pid) for pid in ids})
            weekly.append(match)
            for p in plays:
                a=p["pass"]
                if a["result"]=="intercepted":
                    picks.append(dict(week=week, id=p["id"], player=p.get("defenderID"), name=names.get(p.get("defenderID")),
                                      depth=a.get("targetAirYards"), targetKind=a.get("target"),
                                      arrival=a.get("catchPointDefenderID"), cover=p.get("coverID"),
                                      routeWindow=a.get("separated"), caughtByReceiver=a.get("catchable"),
                                      returnYards=p.get("returnYards",0), detail=p["detail"]))
        assert len(weekly)==17, weekly
        final = state()
        assert final["week"]==19
        finalCards=cards()
        clubs={}
        for team, lines in final["teamStatistics"].items():
            positionPicks=Counter()
            for pid, line in lines.items():
                positionPicks[positions.get(int(pid),"unlisted")] += line.get("interceptionsMade",0)
            clubs[team]=dict(interceptions=sum(positionPicks.values()),
                             byPosition={k:v for k,v in positionPicks.items() if v},
                             passBreakups=sum(l.get("passBreakups",0) for l in lines.values()),
                             attempts=sum(l.get("attempts",0) for l in lines.values()),
                             thrown=sum(l.get("interceptions",0) for l in lines.values()))
        assert sum(t["interceptions"] for t in clubs.values())==sum(t["thrown"] for t in clubs.values())
        assert clubs[str(club)]["interceptions"]==len(picks)
        people={}
        for p in pair:
            pid=p["id"]
            line=final["teamStatistics"][str(club)][str(pid)]
            people[p["name"]]=dict(id=pid,season=line,openingCard=scout[pid]["detail"],
                                   finalCard=finalCards[pid]["detail"],skills=p["skills"])
        result=dict(team=club_name,scheme=opening["clubs"][club]["plan"]["defense"],promoted=promote,
                    weekly=weekly,interceptions=picks,corners=people,league=clubs)
        send("load",key=key)
        assert cards()[ids[0]]["detail"]==finalCards[ids[0]]["detail"]
    return result


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine",type=Path);p.add_argument("folder",type=Path);p.add_argument("output",type=Path)
    p.add_argument("--club",type=int,default=3);p.add_argument("--promote",action="store_true")
    a=p.parse_args()
    a.output.write_text(json.dumps(play(a.engine,a.folder,a.club,a.promote),ensure_ascii=False,indent=2),encoding="utf-8")
