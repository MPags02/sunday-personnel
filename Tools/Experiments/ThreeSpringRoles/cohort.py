"""Follow a drafted linebacker and the player initially ahead of him through three normal Windows springs."""

import argparse
import json
import runpy
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def pick_to_camp(send, key=None):
    board = send("draft")
    chosen = None
    while board.get("phase") == "Draft":
        available = [r for r in board["rows"] if any(a["code"] == "pick" for a in r.get("actions", []))]
        if chosen is None and key is not None:
            choice = next(r for r in available if r.get("scouting", {}).get("position") == key)
            chosen = choice
        else:
            choice = available[0]
        board = send("pick", key=choice["key"], screen="Scouting")
    return chosen


def spring(send, keep_player=None):
    send("freeAgency")
    for _ in range(6):
        send("resolve")
    pick = pick_to_camp(send, keep_player)
    cut = send("finishPreseason")
    if pick:
        player = next((r for r in cut["rows"] if r["key"] == pick["key"]), None)
        if player and any(a["code"] == "protect" for a in player.get("actions", [])):
            send("protect", key=pick["key"], screen="Cutdown")
    send("camp")
    send("next")
    return pick


def prepare(executable, root):
    saves = root / "opening"
    saves.mkdir(parents=True)
    with engine(executable, saves) as send:
        jobs = send("new", seed=83751)
        cid = jobs["careerID"]
        job = jobs["rows"][0]
        send("job", key=job["key"])
        send("seasonEnd")
        office = send("retention")
        if not office.get("phase"):
            send("job", key=office["rows"][0]["key"])
        pick = spring(send, keep_player="LB")
        file = saves / (cid + ".career")
        state = read_career(file, include_history=False)
        club = state["userClub"]
        depth = [p for p in state["clubs"][club]["players"] if p["position"] == "LB"]
        rookie = next(p for p in depth if str(p["id"]) == pick["key"])
        veteran = next(p for p in depth if p["id"] != rookie["id"] and p["age"] >= 26)
        result = {
            "cid": cid,
            "club": club,
            "clubName": state["clubs"][club]["name"],
            "rookie": rookie["id"],
            "veteran": veteran["id"],
            "openingDepth": [(p["id"], p["name"], p["age"]) for p in depth],
            "draftFile": pick["scouting"].get("brief"),
        }
        (root / "opening.json").write_text(json.dumps(result, indent=2), encoding="utf-8")


def collect(send, state, pid, year):
    owner = next((c for c in state["clubs"] if any(p["id"] == pid for p in c["players"])), None)
    if owner:
        rank = [p["id"] for p in owner["players"] if p["position"] == "LB"].index(pid) + 1
        player = next(p for p in owner["players"] if p["id"] == pid)
        screen = "Roster" if owner["id"] == state.get("userClub") else "Club/" + str(owner["id"])
    else:
        rank = None
        player = next((p for p in state["market"]["freeAgents"] if p["id"] == pid), None)
        screen = "Free agents"
        if player is None:
            player = next(
                (e["athlete"] for e in state.get("retirees", []) if e["athlete"]["id"] == pid), None
            )
    card = next((r for r in send("view", screen=screen)["rows"] if r["key"] == str(pid)), None)
    season = next((r for r in state.get("playerHistory", {}).get(str(pid), []) if r["year"] == year), {})
    line = season.get("line") or state["statistics"].get(str(pid), {})
    return {
        "name": player["name"] if player else None,
        "age": player["age"] if player else None,
        "skills": player["skills"] if player else None,
        "club": owner["name"] if owner else None,
        "depth": rank,
        "line": line,
        "review": season.get("development"),
        "screen": screen,
        "cardHistory": (card or {}).get("careerNotes"),
        "cardDetail": (card or {}).get("detail"),
    }


def career(executable, root, priority):
    initial = json.loads((root / "opening.json").read_text(encoding="utf-8"))
    folder = root / priority
    folder.mkdir()
    cid = initial["cid"]
    save = folder / (cid + ".career")
    shutil.copyfile(root / "opening" / save.name, save)
    result = []
    with engine(executable, folder) as send:
        send("load", key=cid)
        for year in range(2027, 2030):
            live = read_career(save, include_history=False)
            if live.get("userClub") == initial["club"]:
                page = send("view", screen="Roster")
                row = next((r for r in page["rows"] if r["key"] == str(initial[priority])), None)
                while row and any(a["code"] == "raise" for a in row.get("actions", [])):
                    page = send("raise", key=row["key"], screen="Roster")
                    row = next(r for r in page["rows"] if r["key"] == str(initial[priority]))
            live = read_career(save, include_history=False)
            old = {k: collect(send, live, initial[k], year) for k in ["rookie", "veteran"]}
            send("seasonEnd")
            shutil.copyfile(save, folder / f"{year}-review.checkpoint")
            send("retention")
            send("load", key=cid)
            advanced = read_career(save)
            new = {k: collect(send, advanced, initial[k], year) for k in ["rookie", "veteran"]}
            result.append(
                {
                    "year": year,
                    "club": live.get("userClub"),
                    "scheme": live["clubs"][initial["club"]]["plan"]["defense"],
                    "opening": old,
                    "spring": new,
                }
            )
            (root / (priority + ".json")).write_text(json.dumps(result, indent=2), encoding="utf-8")
            print(
                year,
                priority,
                [(k, new[k]["name"], new[k]["line"].get("snaps", 0), new[k]["review"]) for k in new],
                flush=True,
            )
            if year < 2029:
                if advanced.get("userClub") is None:
                    jobs = send("view", screen="Office")
                    send("job", key=jobs["rows"][0]["key"])
                spring(send)


def reopen_springs(executable, root, priority):
    initial = json.loads((root / "opening.json").read_text(encoding="utf-8"))
    results = json.loads((root / (priority + ".json")).read_text(encoding="utf-8"))
    for season in results:
        year = season["year"]
        folder = root / (priority + "-reopened-" + str(year))
        folder.mkdir()
        cid = initial["cid"]
        file = folder / (cid + ".career")
        shutil.copyfile(root / priority / f"{year}-review.checkpoint", file)
        with engine(executable, folder) as send:
            send("load", key=cid)
            send("retention")
            send("load", key=cid)
            archived = read_career(file)
            spring = {role: collect(send, archived, initial[role], year) for role in ("rookie", "veteran")}
            for role, player in spring.items():
                assert player["skills"] == season["spring"][role]["skills"]
                assert player["line"].get("snaps", 0) > 0 and player["review"] is not None
            season["spring"] = spring
    (root / (priority + ".json")).write_text(json.dumps(results, indent=2), encoding="utf-8")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine", type=Path)
    p.add_argument("folder", type=Path)
    p.add_argument("mode", choices=["prepare", "rookie", "veteran", "reopen-rookie", "reopen-veteran"])
    args = p.parse_args()
    if args.mode == "prepare":
        prepare(args.engine, args.folder)
    elif args.mode.startswith("reopen-"):
        reopen_springs(args.engine, args.folder, args.mode.removeprefix("reopen-"))
    else:
        career(args.engine, args.folder, args.mode)
