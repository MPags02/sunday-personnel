"""Scout and draft a receiver, then reopen his and a veteran's files after two seasons.

Run with a packaged PersonnelEngine.exe and a new save directory. Seed 843917 follows
a change of GM jobs. Seed 28501 keeps the same GM while the veteran changes clubs.
"""
import argparse
import json
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career
from replay_tight_end_careers import advance_market, choose, pickable, prospects

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]
spring = runpy.run_path(str(ROOT / "Tools/Experiments/ThreeSpringRoles/cohort.py"))["spring"]


def scout_and_draft(send):
    board = send("view", screen="Scouting")
    receivers = [r for r in prospects(board) if r["scouting"]["position"] == "WR"
                 and 25 <= r["scouting"]["rank"] <= 145][:4]
    for row in receivers:
        key, role = row["key"], row["scouting"]["roles"][0]["name"]
        for action in ("boardRole", "film", "workout", "interview"):
            current = next(r for r in prospects(board) if r["key"] == key)
            if action != "boardRole" and not any(a["code"] == action for a in current["actions"]):
                send("week")
                board = send("view", screen="Scouting")
            fields = {"option": role} if action in ("boardRole", "film") else {}
            board = send(action, screen="Scouting", key=key, **fields)
    send("seasonEnd")
    advance_market(send)
    board = send("draft")
    key = None
    visited = {r["key"] for r in receivers}
    while board.get("phase") == "Draft":
        available = pickable(board)
        if key is None:
            choice = next(r for r in available if r["key"] in visited)
            key = choice["key"]
        else:
            choice = choose(available, ("CB", "OT", "EDGE"))
        board = send("pick", screen="Scouting", key=choice["key"])
    cutdown = send("finishPreseason")
    signed = next(r for r in cutdown["rows"] if r["key"] == key)
    if any(a["code"] == "protect" for a in signed["actions"]):
        send("protect", screen="Cutdown", key=key)
    send("camp")
    send("next")
    return key


def file_after_season(send, state, key):
    club = next(c for c in state["clubs"] if any(str(p["id"]) == key for p in c["players"]))
    screen = "Roster" if club["id"] == state["userClub"] else f"Club/{club['id']}"
    card = next(r for r in send("view", screen=screen)["rows"] if r["key"] == key)
    reports = card.get("reports", {})
    return {"name": card["card"]["name"], "club": club["name"], "screen": screen,
            "career": card.get("careerNotes", []), "season": reports.get("seasonStats"),
            "development": reports.get("development"), "draft": reports.get("draft"),
            "archivedReceiving": {str(s["year"]): {k: s["line"][k] for k in
                                  ("catches", "targets", "receivingYards", "receivingTD", "snaps")}
                                  for s in state["playerHistory"][key]}}


def run(executable, folder, seed):
    folder.mkdir(parents=True)
    with engine(executable, folder) as send:
        jobs = send("new", seed=seed)
        career = jobs["careerID"]
        path = folder / (career + ".career")
        send("job", key=jobs["rows"][0]["key"])
        rookie = scout_and_draft(send)
        start = read_career(path, include_history=False)
        team = start["clubs"][start["userClub"]]
        veteran = max((p for p in team["players"] if p["position"] == "WR" and str(p["id"]) != rookie),
                      key=lambda p: p["age"])
        seasons = []
        for year in (2027, 2028):
            roster = send("view", screen="Roster")
            row = next((r for r in roster["rows"] if r["key"] == rookie), None)
            while row and any(a["code"] == "raise" for a in row["actions"]):
                roster = send("raise", screen="Roster", key=rookie)
                row = next(r for r in roster["rows"] if r["key"] == rookie)
            for _ in range(18):
                send("week")
            send("seasonEnd")
            send("retention")
            office = send("load", key=career)
            if not office.get("phase"):
                send("job", key=office["rows"][0]["key"])
                send("load", key=career)
            state = read_career(path)
            seasons.append({"year": year, "observer": state["clubs"][state["userClub"]]["name"],
                            "players": [file_after_season(send, state, key) for key in (rookie, str(veteran["id"]))]})
            if year == 2027:
                spring(send)
    (folder / "seasons.json").write_text(json.dumps(seasons, indent=2) + "\n", encoding="utf-8")
    return seasons


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("new_save_directory", type=Path)
    parser.add_argument("--seed", type=int, choices=(843917, 28501), default=843917)
    args = parser.parse_args()
    for season in run(args.engine, args.new_save_directory.resolve(), args.seed):
        for player in season["players"]:
            print(season["year"], player["name"], player["club"], player["archivedReceiving"][str(season["year"])])
