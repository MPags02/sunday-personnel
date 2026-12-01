"""Scout defenders, choose from a late board and follow their actual roster decisions for two seasons."""
import argparse
import json
from pathlib import Path
import re
import shutil

from replay_tight_end_careers import advance_market, pickable, read_career, session


def write(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")


def rows(page):
    return {r["key"]: r for r in page["rows"]}


def role_targets(send, board):
    targets = {}
    for position, role, target_rank in [("CB", "Man coverage", 149), ("LB", "Run-fit linebacker", 171),
                                        ("EDGE", "Pass rusher", 181), ("S", "Zone coverage", 199),
                                        ("DT", "Run defender", 213)]:
        options = [r for r in board["rows"] if r.get("scouting", {}).get("position") == position]
        selected = min(options, key=lambda r: abs(r["scouting"]["rank"] - target_rank))
        key = selected["key"]
        board = send("boardRole", screen="Scouting", key=key, option=role)
        board = send("film", screen="Scouting", key=key, option=role)
        send("pin", screen="Scouting", key=key)
        send("week")
        board = send("workout", screen="Scouting", key=key)
        targets[key] = rows(board)[key]["scouting"]
    return targets


def draft(send, targets, cohort, first_year, secondary=False):
    board = send("draft")
    while board.get("phase") == "Draft":
        available = pickable(board)
        rd = int(re.search(r"Round (\d+)", board["subtitle"]).group(1))
        viable = [r for r in available if r["key"] in targets]
        if first_year and secondary and rd in (5, 6):
            backs = [r for r in available if r["scouting"]["position"] in ("CB", "S")]
            if backs:
                back = next((r for r in backs if r["key"] in targets), backs[0])
                role = "Man coverage" if back["scouting"]["position"] == "CB" else "Zone coverage"
                board = send("boardRole", screen="Scouting", key=back["key"], option=role)
                back = rows(board)[back["key"]]
                if not any(v["method"] == "Game film" and v.get("roleName") == role for v in back["scouting"]["visits"]):
                    if any(a["code"] == "film" and a.get("option") == role for a in back["actions"]):
                        board = send("film", screen="Scouting", key=back["key"], option=role)
                available = pickable(board)
                viable = [rows(board)[back["key"]]]
        if first_year and rd >= 5 and viable:
            pick = min(viable, key=lambda r: r["scouting"]["rank"])
            cohort[pick["key"]] = {"name": pick["scouting"]["name"], "clock": board["subtitle"],
                                   "report": pick["scouting"], "alternatives": [
                                       r["scouting"] for r in available if r["key"] != pick["key"]
                                   ][:3]}
        else:
            pick = next((r for r in available if r["scouting"]["position"] in ("OT", "OG", "WR", "RB")
                         and r["key"] not in targets), available[0])
        board = send("pick", screen="Scouting", key=pick["key"])


def inspect_players(send, state, cohort):
    club_pages = {}
    free_agents = None
    own = rows(send("view", screen="Roster"))
    reports = {}
    for key, chosen in cohort.items():
        employer = next((c for c in state["clubs"] if any(str(p["id"]) == key for p in c["players"])), None)
        status = "Active roster" if employer else None
        if not employer:
            reserves = (state.get("market") or {}).get("reserves") or {}
            for collection, label in (("practice", "Practice squad"), ("injured", "Injured reserve")):
                for club_id, members in (reserves.get(collection) or {}).items():
                    if any(str(p["id"]) == key for p in members):
                        employer = state["clubs"][int(club_id)]
                        status = label
            if not employer and any(str(p["id"]) == key for p in state["market"].get("freeAgents", [])):
                status = "Free agent"
        player = own.get(key)
        if not player and employer and status == "Active roster":
            index = employer["id"]
            if index not in club_pages:
                club_pages[index] = rows(send("view", screen=f"Club/{index}"))
            player = club_pages[index].get(key)
        elif not player and status == "Free agent":
            if free_agents is None:
                free_agents = rows(send("view", screen="Free agents"))
            player = free_agents.get(key)
        reports[key] = {"name": chosen["name"], "club": employer and employer["name"], "status": status, "row": player,
                        "line": state["statistics"].get(key), "history": state.get("playerHistory", {}).get(key, [])}
    return reports


def run(engine, out, seed, job, secondary):
    case = out / f"{seed}-{job}"
    case.mkdir(parents=True)
    with session(engine, case) as send:
        jobs = send("new", seed=seed)
        save = case / (jobs["careerID"] + ".career")
        offer = jobs["rows"][job]
        send("job", key=offer["key"])
        targets = role_targets(send, send("view", screen="Scouting"))
        write(case / "board.json", {"job": offer["cells"], "studied": targets})
        send("seasonEnd")
        cohort = {}
        for year in [1, 2]:
            advance_market(send)
            draft(send, targets, cohort, year == 1, secondary)
            if year == 1:
                assert cohort, "No studied late-round defender reached this draft"
                write(case / "selections.json", cohort)
                print(seed, offer["cells"][0], [(p["name"], p["clock"]) for p in cohort.values()], flush=True)
            cuts = rows(send("finishPreseason"))
            if year == 2:
                shutil.copyfile(save, case / "second-cutdown.career")
            write(case / f"camp-{year}.json", {k: cuts.get(k) for k in cohort})
            if year == 1:
                for key in cohort:
                    if cuts.get(key) and cuts[key]["cells"][2] == "Release":
                        cuts = rows(send("protect", screen="Cutdown", key=key))
            send("camp")
            send("next")
            roster = rows(send("view", screen="Roster"))
            write(case / f"opening-{year}.json", {k: roster.get(k) for k in cohort})
            send("week")
            state = read_career(save, include_history=False)
            game = state["latestGame"]
            write(case / f"week1-{year}.json", {k: game["players"].get(k) for k in cohort})
            send("seasonEnd")
            state = read_career(save)
            result = inspect_players(send, state, cohort)
            write(case / f"season-{year}.json", result)
            shutil.copyfile(save, case / f"season-{year}.career")
            print(seed, year, [(p["name"], p["club"], (p["line"] or {}).get("snaps")) for p in result.values()], flush=True)


def review_returnees(engine, out, original):
    """Follow the incoming GM's actual camp, preserving club-private prior scouting."""
    out.mkdir(parents=True)
    state = read_career(original, include_history=False)
    save = out / (state["id"] + ".career")
    shutil.copyfile(original, save)
    with session(engine, out, state["id"]) as send:
        advance_market(send)
        draft(send, {}, {}, False)
        page = send("finishPreseason")
        shutil.copyfile(save, out / "second-cutdown.career")
        state = read_career(save, include_history=False)
        draft_year = state["year"]
        returnees = {}
        for entry in page["rows"]:
            key = entry["key"]
            prospect = state["draftArchive"].get(key) or {}
            if prospect.get("collegeClassYear") != draft_year or (prospect.get("draftSlot") or 0) < 129:
                continue
            last = state["market"]["lastSeason"].get(key)
            if last and last.get("snaps", 0):
                returnees[key] = {"row": entry, "lastSeason": last, "selection": prospect.get("draftSlot")}
        write(out / "returnees.json", returnees)
        for k, row in returnees.items():
            print(k, row["row"]["cells"][:3], row["lastSeason"]["snaps"], row["lastSeason"].get("specialSnaps"), flush=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("seed", type=int)
    cli.add_argument("job", type=int)
    cli.add_argument("--secondary", action="store_true", help="Study and select a remaining defensive back on day three.")
    cli.add_argument("--camp-source", type=Path, help="Replay the next cutdown from an authentic end-of-year career.")
    args = cli.parse_args()
    if args.camp_source:
        review_returnees(args.engine.resolve(), args.output.resolve(), args.camp_source.resolve())
    else:
        run(args.engine.resolve(), args.output.resolve(), args.seed, args.job, args.secondary)
