"""From the same seed-96317 pick #6, scout two receiving tight ends and start each in a separate career."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import choose, pickable, read_career, save_json, session


PROSPECTS = ("Nathan Tanner", "Everett Briggs")


def replay(engine, source, folder, target):
    folder.mkdir()
    game = read_career(source, include_history=False)
    save = folder / (game["id"] + ".career")
    shutil.copyfile(source, save)
    with session(engine, folder, game["id"]) as send:
        board = send("view", screen="Scouting")
        assert game["userClub"] == 23 and game["draft"]["cursor"] == 5
        for name in PROSPECTS:
            prospect = next(r for r in pickable(board) if name in r["cells"])
            key = prospect["key"]
            role = "Receiving tight end"
            for code in ("boardRole", "film", "workout"):
                prospect = next(r for r in pickable(board) if r["key"] == key)
                if not any(a["code"] == code and (code != "film" or a.get("option") == role)
                           for a in prospect.get("actions", [])):
                    continue
                fields = {"option": role} if code != "workout" else {}
                board = send(code, screen="Scouting", key=key, **fields)
            prospect = next(r for r in pickable(board) if r["key"] == key)
            save_json(folder / (name + ".json"), prospect)
        starters = {}
        while board.get("phase") == "Draft":
            pick = read_career(save, include_history=False)["draft"]["cursor"] + 1
            pool = pickable(board)
            if pick == 6:
                row = next(r for r in pool if target in r["cells"])
                starters["TE"] = row["key"]
            elif pick == 44:
                row = choose(pool, ("OT",))
                starters["OT"] = row["key"]
            else:
                row = choose(pool, ("EDGE", "WR", "OG", "S"))
            board = send("pick", screen="Scouting", key=row["key"])
        cutdown = send("finishPreseason")
        for key in starters.values():
            row = next(r for r in cutdown["rows"] if r["key"] == key)
            if row["cells"][2] == "Release":
                cutdown = send("protect", screen="Cutdown", key=key)
        send("camp")
        send("next")
        for position, key in starters.items():
            roster = send("view", screen="Roster")
            row = next(r for r in roster["rows"] if r["key"] == key)
            while row["cells"][1] != position + "1":
                roster = send("raise", screen="Roster", key=key)
                row = next(r for r in roster["rows"] if r["key"] == key)
        shutil.copyfile(save, folder / "opening-day.career")
        for _ in range(4):
            send("week")
        send("seasonEnd")
    with session(engine, folder, game["id"]) as send:
        roster = send("view", screen="Roster")
        player = next(r for r in roster["rows"] if r["key"] == starters["TE"])
        save_json(folder / "reopened-tight-end.json", player)
    game = read_career(save, include_history=False)
    scores = [(f["homeScore"], f["awayScore"]) if f["home"] == 23 else (f["awayScore"], f["homeScore"])
              for f in game["schedule"] if f["week"] <= 18 and 23 in (f["home"], f["away"])]
    print(target, player["reports"]["seasonStats"][:2], sum(us > them for us, them in scores),
          "wins,", sum(us for us, them in scores), "points")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("on_clock", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        parser.error("Choose a fresh output folder.")
    for name in PROSPECTS:
        replay(args.engine.resolve(strict=True), args.on_clock.resolve(strict=True), output / name, name)
