"""Run ordinary Windows seasons and inspect the three film entry points after reopening."""

import argparse
from collections import Counter
import json
from pathlib import Path
import runpy
import shutil
import sys

repo = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(repo / "Tools"))
from audit_simulation import advance_offseason, read_career
engine = runpy.run_path(str(repo / "Windows/test-spring-bid-order.py"))["engine"]


def observe_film(send, event, club):
    player = event["passerID"]
    rows = []
    for screen in ("Film", f"Box/{club}/player/{player}", f"Box/{club}/stat/Rushing yards"):
        page = send("view", screen=screen)
        row = next(row for row in page["rows"] if row["key"] == str(event["id"]))
        rows.append({"screen":screen, "cells":row["cells"], "chart":row.get("snapChart", []), "detail":row["detail"]})
    return rows


def injury_events(state, player, year):
    return [{"week": row["week"], "club": row["club"], "expectedWeeks": row["expectedWeeks"],
             "exit": row.get("exit",{}).get("clock")}
            for row in state.get("injuriesByPlayer",{}).get(str(player),[]) if row["year"]==year]


def run(executable, folder, seed, club, passer, seasons):
    folder.mkdir(parents=True)
    records = []
    with engine(executable, folder) as send:
        jobs = send("new", seed=seed)
        file = folder / (jobs["careerID"] + ".career")
        send("job", key=str(club))
        for index in range(seasons):
            opening = read_career(file, include_history=False)
            team = next((c for c in opening["clubs"] if any(p["id"]==passer for p in c["players"])), None)
            player = next((p for p in (team or {}).get("players", []) if p["id"]==passer), None)
            if team and team["id"] == opening.get("userClub"):
                roster = send("view", screen="Roster")
                row = next(r for r in roster["rows"] if r["key"] == str(passer))
                while any(a["code"]=="raise" for a in row.get("actions",[])):
                    roster = send("raise",screen="Roster",key=str(passer))
                    row = next(r for r in roster["rows"] if r["key"] == str(passer))
            counts = Counter()
            scores = []
            example = None
            for week in range(1, 19):
                send("week")
                state = read_career(file,include_history=False)
                match = state.get("latestGame") or {}
                info = (match.get("playedFixture") or {}).get("scheduled",{})
                if info.get("week") != week:
                    continue
                counts["games"] += 1
                scores.append([match["homePoints"],match["awayPoints"]])
                for play in match["events"]:
                    if play.get("readOption",{}).get("kept"):
                        counts["designedKeeps"] += 1
                    pass_ = play.get("pass")
                    if not pass_:
                        continue
                    counts["dropbacks"] += 1
                    pressured = pass_["pressured"]
                    if pressured:
                        counts["pressured"] += 1
                    if pass_["result"] == "sacked":
                        counts["sacks"] += 1
                        counts["sackYards"] -= play["yards"]
                    if pass_["result"] != "scrambled":
                        continue
                    label = "pressuredRuns" if pressured else "cleanRuns"
                    counts[label] += 1
                    counts[label+"Yards"] += play["yards"]
                    if play["passerID"] == passer:
                        counts["trackedQB"+label] += 1
                    if pass_.get("cleanPocketRunDepth") is None:
                        assert pressured
                        continue
                    assert not pressured and not pass_["separated"] and pass_["secondRead"]["open"] is False
                    assert not play.get("targetID") and not play.get("defenderID") and not play.get("readOption")
                    assert play["passerID"] == play["carrierID"] and pass_["actionTime"] < pass_["pressureTime"]
                    if example is None and play["passerID"] == passer:
                        if index == 0:
                            shutil.copyfile(file, folder / "clean-run.checkpoint")
                        send("load",key=file.stem)
                        rows = observe_film(send,play,play["offenseID"])
                        for row in rows:
                            assert row["cells"][2].startswith("Clean-pocket scramble"),row
                            assert any("Escape lane" in f and "yd deep" in f for f in row["chart"]),row
                            assert "Pressure:" not in row["detail"],row
                        example = {"week":week,"fixture":info["fixture"],"play":play["id"],
                                   "down":play["down"],"distance":play["toGo"],"spot":play["spot"],"rows":rows}
            send("seasonEnd")
            send("load",key=file.stem)
            closed = read_career(file,include_history=False)
            line = closed["statistics"].get(str(passer),{})
            usage = line.get("rushUsage",{})
            runs = usage.get("runs",[])
            typed = dict(zip(runs[::2],runs[1::2])) if isinstance(runs,list) else runs
            subset = usage.get("cleanPocketRuns",{})
            if team and team["id"]==opening.get("userClub"):
                assert subset.get("carries",0)==counts["trackedQBcleanRuns"]
                assert typed.get("Scrambles",{}).get("carries",0)==counts["trackedQBcleanRuns"]+counts["trackedQBpressuredRuns"]
            records.append({"year":opening["year"],"team":(team or {}).get("name"),"name":(player or {}).get("name"),
                            "age":(player or {}).get("age"),"speed":(player or {}).get("skills",{}).get("speed"),
                            "sacks":line.get("sacksTaken",0),"attempts":line.get("attempts",0),"scrambles":typed.get("Scrambles"),
                            "cleanScrambles":subset or None,"keeps":typed.get("Designed keeps"),"scores":scores,
                            "gamebooks":dict(counts),"example":example,"injuries":injury_events(closed,passer,opening["year"])})
            (folder/"years.json").write_text(json.dumps(records,indent=2))
            print(opening["year"],counts["games"],counts["cleanRuns"],counts["trackedQBcleanRuns"],flush=True)
            if index+1 < seasons:
                advance_offseason(send,file.stem,opening["year"])


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("executable",type=Path)
    p.add_argument("folder",type=Path)
    for name in ("seed","club","passer","years"):
        p.add_argument(name,type=int)
    args=p.parse_args()
    run(args.executable,args.folder,args.seed,args.club,args.passer,args.years)
