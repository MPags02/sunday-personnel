"""Follow K/P studies, free-agent bids, draft, camp and real annual work in the Windows game."""
import argparse
import json
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import pickable, read_career, session


def athletes(state):
    available = {p["id"]: ("free agent", p) for p in state["market"]["freeAgents"]}
    reserves = state["market"].get("reserves") or {}
    for group in ("injured", "practice"):
        for club, players in reserves.get(group, {}).items():
            for p in players:
                available[p["id"]] = (f"{group} {club}", p)
    for row in reserves.get("waivers", []):
        p = row["athlete"]
        available[p["id"]] = ("waivers", p)
    for club in state["clubs"]:
        for p in club["players"]:
            available[p["id"]] = (club["name"], p)
    return available


def kicking(line):
    return {key:line[key] for key in ("snaps", "specialSnaps", "fieldGoals", "fieldGoalAttempts", "kickScoring", "punting") if key in line}


def athlete(p):
    return {key:p[key] for key in ("id", "name", "age", "position", "skills")}


def capture_row(row):
    if not row:
        return None
    return {key:row[key] for key in ("key", "cells", "detail", "reports", "scouting") if key in row}


def scout(send, target):
    page = send("view", screen="Scouting")
    candidates = [r for r in page["rows"] if r.get("scouting", {}).get("position") == target]
    candidates = sorted(candidates, key=lambda r:r["scouting"]["rank"])
    observed = {}
    if not candidates:
        return observed
    for index, prospect in enumerate((candidates[0], candidates[-1])):
        key = prospect["key"]
        for method in ("film", "workout"):
            row = next(r for r in page["rows"] if r["key"] == key)
            action = next((a for a in row.get("actions", []) if a["code"] == method), None)
            if not action:
                send("week")
                page = send("view", screen="Scouting")
                row = next(r for r in page["rows"] if r["key"] == key)
                action = next((a for a in row.get("actions", []) if a["code"] == method), None)
            if action:
                page = send(method,key=key,screen="Scouting",**({"option":action["option"]} if action.get("option") else {}))
        observed[key] = capture_row(next(r for r in page["rows"] if r["key"] == key))
    return observed


def record(engine, dest, seed, years, initial_pos):
    dest.mkdir(parents=True,exist_ok=False)
    folder = dest / "career"
    folder.mkdir()
    result = {"seed":seed, "spring":{}, "snapshots":{}}
    with session(engine, folder) as send:
        jobs = send("new",seed=seed)
        identity = jobs["careerID"]
        save = folder / (identity + ".career")
        send("job",key=jobs["rows"][0]["key"])
    for lap in range(years + 1):
        with session(engine,folder,identity) as send:
            opening = read_career(save,include_history=False)
            year = opening["year"]
            target = initial_pos if lap % 2 == 0 else ("P" if initial_pos == "K" else "K")
            studies = scout(send,target) if lap < years else {}
            send("seasonEnd")
            played = read_career(save,include_history=False)
            season_work = played["statistics"]
            job = send("retention")
            if not job.get("phase"):
                send("job",key=job["rows"][0]["key"])
            state = read_career(save,include_history=False)
            current = athletes(state)
            snapshots = {}
            for pid,(team,p) in current.items():
                if p["position"] in ("K", "P"):
                    snapshots[pid] = {**athlete(p), "status":team, "work":kicking(season_work.get(str(pid),{}))}
            for record in state.get("retirees",[]):
                p = record["athlete"]
                if p["position"] in ("K","P") and pid_in_result(p["id"],result):
                    snapshots.setdefault(p["id"],{**athlete(p), "status":"retired", "work":kicking(season_work.get(str(p["id"]),{}))})
            result["snapshots"][year] = snapshots
            if lap == years:
                break
            market = send("freeAgency", screen="Free agents")
            quotes = {int(r["key"]):r for r in market["rows"] if r["key"].isdigit()}
            state = read_career(save,include_history=False)
            spring = {"market":{}, "picks":[], "studies":studies}
            for p in state["market"]["freeAgents"]:
                if p["position"] in ("K","P") and p["age"] >= 25:
                    row = quotes.get(p["id"])
                    spring["market"][p["id"]] = {**athlete(p), "work":kicking(season_work.get(str(p["id"]),{})),
                                                  "card":capture_row(row)}
            if lap == 0:
                shutil.copyfile(save,dest/"first-free-agency.career")
                options = [p for p in spring["market"].values() if p["position"] != target and p["id"] in quotes
                           and any(a["code"] == "offer" for a in quotes[p["id"]].get("actions",[]))]
                options.sort(key=lambda p:(p["work"].get("fieldGoalAttempts",0) + (p["work"].get("punting") or {}).get("punts",0)),
                             reverse=True)
                for p in options:
                    action = next(a for a in quotes[p["id"]]["actions"] if a["code"] == "offer")
                    annual = max(1200, int(1.25 * (action.get("annual") or 1000)))
                    try:
                        send("offer",key=str(p["id"]),screen="Free agents",annual=annual,years=1,guaranteed=annual,option="Even")
                    except ValueError:
                        continue
                    spring["offer"] = {"id":p["id"], "name":p["name"],"annual":annual}
                    break
            for _ in range(6):
                send("resolve")
            if "offer" in spring:
                p = spring["offer"]
                p["destination"] = athletes(read_career(save,include_history=False)).get(p["id"],("unavailable",))[0]
            board = send("draft")
            mine = []
            while board.get("phase") == "Draft":
                pool = pickable(board)
                specialists = [r for r in pool if r["scouting"]["position"] == target]
                due = specialists and not any(p["pos"] == target for p in mine) and (
                    len(mine) >= 5 or (len(mine) >= 3 and len(specialists) <= 2))
                if due:
                    pick = next((r for r in specialists if r["key"] in studies),specialists[0])
                else:
                    pick = next((r for r in pool if r["scouting"]["position"] in ("OT","CB","WR","LB")),pool[0])
                mine.append({"id":int(pick["key"]),"pos":pick["scouting"]["position"],"name":pick["scouting"]["name"],
                             "clock":board["subtitle"]})
                board = send("pick",key=pick["key"],screen="Scouting")
            camp = send("finishPreseason")
            mine_ids = {str(p["id"]) for p in mine if p["pos"] == target}
            spring["my_picks"] = mine
            spring["camp"] = [capture_row(r) for r in camp["rows"] if r["key"] in mine_ids]
            if lap == 0:
                shutil.copyfile(save,dest/"first-cutdown.career")
            send("camp")
            send("next")
            state = read_career(save,include_history=False)
            for file in state["draftArchive"].values():
                p = file["athlete"]
                if p["position"] not in ("K","P") or file.get("collegeClassYear") != year + 1:
                    continue
                spring["picks"].append({**athlete(p),"team":file.get("teamID"),"slot":file.get("draftSlot"),
                                        "rank":file.get("publicRank"),"reps":file.get("collegeSnaps"),
                                        "file":file.get("filedSkillRatings")})
            result["spring"][year + 1] = spring
            print(seed,year+1,"market",len(spring["market"]),"specialists",[(r["name"],r["slot"]) for r in spring["picks"]],
                  "bid",spring.get("offer"),"own",[(r["name"],r["clock"]) for r in mine if r["pos"] == target],flush=True)
        (dest/"seasons.json").write_text(json.dumps(result,ensure_ascii=False),encoding="utf8")
    (dest/"seasons.json").write_text(json.dumps(result,ensure_ascii=False),encoding="utf8")


def pid_in_result(pid, result):
    return any(pid in spring["market"] or any(p["id"] == pid for p in spring["picks"]) for spring in result["spring"].values())


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("empty_output", type=Path)
    cli.add_argument("seed", type=int)
    cli.add_argument("position", choices=("K","P"))
    cli.add_argument("--years",type=int,default=4)
    args = cli.parse_args()
    record(args.engine.resolve(),args.empty_output.resolve(),args.seed,args.years,args.position)
