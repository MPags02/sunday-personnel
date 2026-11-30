"""Play an ordinary draft on a packaged engine, then follow the selected players and contracts through up to three seasons."""
import argparse
import json
import shutil
from pathlib import Path

from audit_simulation import read_career
from replay_scouting_choices import session


def resolve_free_agency(send):
    review = send("retention")
    if not review.get("phase"):
        send("job", key=review["rows"][0]["key"])
    send("freeAgency")
    for _ in range(6):
        send("resolve")


def select_class(send, quarterback_first, save=None, archive=None):
    board = send("draft")
    if archive:
        shutil.copyfile(save, archive / "first-pick.career")
        (archive / "on-clock.json").write_text(json.dumps(board, ensure_ascii=False), encoding="utf8")
    choices = []
    while board.get("phase") == "Draft":
        available = [r for r in board["rows"] if r.get("scouting") and
                     any(a["code"] == "pick" for a in r.get("actions", []))]
        positions = ("QB",) if not choices and quarterback_first else ("OT", "EDGE", "WR", "CB")
        pick = next((r for r in available if r["scouting"]["position"] in positions), available[0])
        choices.append({"id": pick["key"], "player": pick["cells"], "board": board["subtitle"]})
        board = send("pick", key=pick["key"], screen="Scouting")
    return choices


def location(state, player_id):
    for club in state["clubs"]:
        players = club["players"]
        player = next((p for p in players if p["id"] == player_id), None)
        if player:
            position = [p["id"] for p in players if p["position"] == player["position"]]
            return [club["name"], position.index(player_id) + 1]
    for group in ("injured", "practice"):
        for club, players in state["market"].get("reserves", {}).get(group, {}).items():
            if any(p["id"] == player_id for p in players):
                return [state["clubs"][int(club)]["name"], group]
    return [None, "off active/reserve rosters"]


def audit(folder, years):
    pre = read_career(folder / "predraft.career", include_history=False)
    drafted = read_career(folder / "drafted.career", include_history=False)
    openings = [read_career(folder / f"year-{year}-opening.career", include_history=False) for year in range(1, years + 1)]
    seasons = [read_career(folder / f"year-{year}-finish.career", include_history=False) for year in range(1, years + 1)]
    previous_owners = {(r["year"], r["round"], r["original"]): r["owner"] for r in pre.get("pickRights") or []}
    rows = []
    for selection in drafted["draft"]["selected"]:
        player = selection["athlete"]
        pid, key = player["id"], str(player["id"])
        club = pre["clubs"][selection["teamID"]]
        right = drafted["draft"]["order"][selection["draftSlot"] - 1]
        previous_owner = previous_owners.get((right["year"], right["round"], right["original"]))
        incumbents = [p for p in club["players"] if p["position"] == player["position"]]
        incumbents.extend(p for p in pre["market"].get("reserves", {}).get("injured", {}).get(str(club["id"]), [])
                          if p["position"] == player["position"])
        room = [{"id": p["id"], "name": p["name"], "age": p["age"],
                 "deal": pre["market"]["contracts"].get(str(p["id"])),
                 "extension": pre["market"].get("extensions", {}).get(str(p["id"])),
                 "previousSeason": pre["market"]["lastSeason"].get(str(p["id"]), {})} for p in incumbents]
        rows.append({"pick": selection["draftSlot"], "publicRank": selection["publicRank"],
                     "id": pid, "name": player["name"], "position": player["position"], "club": club["name"],
                     "originatingClub": pre["clubs"][right["original"]]["name"],
                     "ownerBeforeDraft": pre["clubs"][previous_owner]["name"] if previous_owner is not None else None,
                     "human": pre["userClub"] == club["id"], "deal": drafted["market"]["contracts"][key],
                     "roomBeforeDraft": room, "seasons": [
                         {"opening": location(opening, pid), "finish": location(finish, pid),
                          "statistics": finish["statistics"].get(key, {})}
                         for opening, finish in zip(openings, seasons)]})
    path = folder / "draft-room-results.json"
    path.write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf8")
    rooms = {}
    for r in rows:
        if r["position"] == "QB":
            rooms.setdefault(r["club"], []).append((r["pick"], r["name"]))
    print(f"{len(rows)} picks. {sum(map(len, rooms.values()))} QBs. Multiple-QB rooms:",
          {club: picks for club, picks in rooms.items() if len(picks) > 1}, flush=True)
    known = [r for r in rows if r["ownerBeforeDraft"] is not None]
    acquired = sum(r["ownerBeforeDraft"] != r["originatingClub"] for r in known)
    moved = sum(r["ownerBeforeDraft"] != r["club"] for r in known)
    print(f"{len(known)}/{len(rows)} rights matched. Already traded before draft: {acquired}. "
          f"Owner changed during draft: {moved}.", flush=True)


def play(engine, folder, seed, predraft, quarterback_first, years):
    folder.mkdir(parents=True, exist_ok=False)
    saves = folder / "saves"
    saves.mkdir()
    if predraft:
        career = read_career(predraft, include_history=False)["id"]
        save = saves / (career + ".career")
        shutil.copyfile(predraft, save)
    else:
        with session(engine, saves) as send:
            jobs = send("new", seed=seed)
            career = jobs["careerID"]
            save = saves / (career + ".career")
            send("job", key=jobs["rows"][0]["key"])
            send("seasonEnd")
            resolve_free_agency(send)
    shutil.copyfile(save, folder / "predraft.career")
    with session(engine, saves, career) as send:
        choices = select_class(send, quarterback_first, save, folder)
    (folder / "choices.json").write_text(json.dumps(choices, ensure_ascii=False, indent=2), encoding="utf8")
    shutil.copyfile(save, folder / "drafted.career")
    for year in range(1, years + 1):
        with session(engine, saves, career) as send:
            if year > 1:
                resolve_free_agency(send)
                select_class(send, False)
            send("finishPreseason")
            send("camp")
            send("next")
        shutil.copyfile(save, folder / f"year-{year}-opening.career")
        with session(engine, saves, career) as send:
            send("seasonEnd")
        shutil.copyfile(save, folder / f"year-{year}-finish.career")
        print(f"Reopened and completed season {year}.", flush=True)
    audit(folder, years)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path, help="New, empty output directory for isolated saves and the full 224-player audit")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--seed", type=int)
    source.add_argument("--predraft", type=Path, help="Reuse an existing save immediately before the draft opens")
    parser.add_argument("--quarterback-first", action="store_true", help="Change the human GM's first pick to the first available quarterback")
    parser.add_argument("--years", type=int, choices=range(4), default=1)
    args = parser.parse_args()
    play(args.engine.resolve(), args.output.resolve(), args.seed, args.predraft, args.quarterback_first, args.years)
