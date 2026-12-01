"""Replay Jeremiah Lawson's real two-club season, then keep or release him after the final regular-season game."""

import argparse
import json
import shutil
from pathlib import Path

from cohort import engine, read_career


def desk(executable, initial, folder):
    folder.mkdir()
    file = folder / initial.name
    shutil.copyfile(initial, file)
    cid = file.stem
    with engine(executable, folder) as send:
        send("load", key=cid)
        for _ in range(8):
            send("week")
        state = read_career(file, include_history=False)
        source = 13
        club = state["userClub"]
        assert state["week"] == 9 and club == 25
        target = next(p for p in state["clubs"][source]["players"] if p["name"] == "Jeremiah Lawson")
        outgoing = next(p for p in state["clubs"][club]["players"] if p["name"] == "Kareem Quinn")
        room = f"Trade/{source}"
        send("tradeTarget", key=str(target["id"]), option=str(source))
        proposed = send("addTradeAsset", key=f"{club}/player/{outgoing['id']}", screen=room)
        assert any(a["code"] == "completeProposal" for a in proposed["actions"])
        send("completeProposal", screen=room)
        roster = send("view", screen="Roster")
        row = next(r for r in roster["rows"] if r["key"] == str(target["id"]))
        while any(a["code"] == "lower" for a in row.get("actions", [])):
            roster = send("lower", key=row["key"], screen="Roster")
            row = next(r for r in roster["rows"] if r["key"] == str(target["id"]))
        for _ in range(13):
            send("week")
        state = read_career(file, include_history=False)
        assert state["week"] == 22
        splits = {
            t["name"]: line
            for t in state["clubs"]
            if (line := state["teamStatistics"].get(str(t["id"]), {}).get(str(target["id"]), {}))
        }
        assert splits["Silver Basin Comets"]["snaps"] == 600
        assert splits["Piedmont Copperwings"]["snaps"] == splits["Piedmont Copperwings"]["specialSnaps"] == 74
        case = {
            "club": club,
            "source": source,
            "id": target["id"],
            "name": target["name"],
            "cid": cid,
            "splits": splits,
        }
        (folder / "case.json").write_text(json.dumps(case, indent=2), encoding="utf-8")
    return file


def compare(executable, checkpoint, case, folder):
    for label in ["keep", "release"]:
        saves = folder / label
        saves.mkdir()
        file = saves / checkpoint.name
        shutil.copyfile(checkpoint, file)
        cid = case["cid"]
        pid = str(case["id"])
        with engine(executable, saves) as send:
            send("load", key=cid)
            if label == "release":
                roster = send("view", screen="Roster")
                row = next(r for r in roster["rows"] if r["key"] == pid)
                assert any(a["code"] == "release" for a in row.get("actions", []))
                send("release", key=pid)
            send("week")
            before = read_career(file)
            send("retention")
            send("load", key=cid)
            after = read_career(file)
            active = next(
                ((c["id"], p) for c in after["clubs"] for p in c["players"] if str(p["id"]) == pid), None
            )
            free = next((p for p in after["market"]["freeAgents"] if str(p["id"]) == pid), None)
            assert bool(active) != bool(free)
            player = active[1] if active else free
            season = after["playerHistory"][pid][-1]
            screen = "Roster" if active else "Free agents"
            row = next(r for r in send("view", screen=screen)["rows"] if r["key"] == pid)
            output = {
                "player": player["name"],
                "status": "signed" if active else "free",
                "club": active[0] if active else None,
                "skills": player["skills"],
                "review": season.get("development"),
                "splits": season.get("splits"),
                "medical": before.get("injuriesByPlayer", {}).get(pid),
                "screen": screen,
                "careerNotes": row.get("careerNotes", []),
            }
            (folder / (label + ".json")).write_text(json.dumps(output, indent=2), encoding="utf-8")
            print(label, player["name"], output["skills"], flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument(
        "source", type=Path, help="Week 1 from cohort.py prepare, or the checked Week 22 file"
    )
    parser.add_argument("folder", type=Path)
    parser.add_argument("--case", type=Path, help="Reuse case.json from a completed deadline run")
    args = parser.parse_args()
    args.folder.mkdir()
    checkpoint = args.source if args.case else desk(args.engine, args.source, args.folder / "deadline")
    case_path = args.case or args.folder / "deadline/case.json"
    compare(args.engine, checkpoint, json.loads(case_path.read_text(encoding="utf-8")), args.folder)
