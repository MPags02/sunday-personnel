"""Play the #116/#117 tight end draft choices through the Windows engine's normal actions.

python Tools/replay_tight_end_careers.py ENGINE.exe EMPTY_OUTPUT --seed 94223 --years 3
Use --seed 94211 for the in-line prospect. A new save and both depth-chart alternatives
are produced. The observer never writes a rating, injury, draft result, or box score.
"""
import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

from audit_simulation import read_career


@contextmanager
def session(engine, folder, career=None):
    with subprocess.Popen([str(engine)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          encoding="utf-8", creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                          env={**os.environ, "SUNDAY_PERSONNEL_SAVES": str(folder)}) as process:
        def send(action, **fields):
            process.stdin.write(json.dumps({"action": action, **fields}) + "\n")
            process.stdin.flush()
            page = json.loads(process.stdout.readline())
            if page.get("error"):
                raise ValueError(f"{action} {fields}: {page['error']}")
            return page
        try:
            if career:
                send("load", key=career)
            yield send
        finally:
            process.stdin.close()


def advance_market(send):
    page = send("retention")
    if not page.get("phase"):
        send("job", key=page["rows"][0]["key"])
    send("freeAgency")
    for _ in range(6):
        send("resolve")


def save_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")


def prospects(page):
    return [row for row in page["rows"] if row.get("scouting")]


def pickable(page):
    return [row for row in prospects(page) if any(a["code"] == "pick" for a in row.get("actions", []))]


def choose(pool, positions):
    return next((row for row in pool if row["scouting"]["position"] in positions), pool[0])


def draft_and_camp(engine, out, seed):
    folder = out / "draft"
    folder.mkdir()
    with session(engine, folder) as send:
        jobs = send("new", seed=seed)
        career = jobs["careerID"]
        save = folder / (career + ".career")
        send("job", key=jobs["rows"][0]["key"])
        board = send("view", screen="Scouting")
        ends = [r for r in prospects(board) if r["scouting"]["position"] == "TE"]
        study = [r for r in ends if 37 <= r["scouting"]["rank"] <= 98][:4]
        roles = {}
        for index, prospect in enumerate(study if len(study) >= 2 else ends[1:5]):
            key = prospect["key"]
            role = ("Receiving tight end", "In-line blocker")[index % 2]
            roles[key] = role
            for action in ("boardRole", "film", "workout", "pin"):
                if action in ("film", "workout"):
                    row = next(r for r in prospects(board) if r["key"] == key)
                    if not any(a["code"] == action and (action != "film" or a.get("option") == role)
                               for a in row.get("actions", [])):
                        send("week")
                        board = send("view", screen="Scouting")
                fields = {"option": role} if action in ("boardRole", "film") else {}
                board = send(action, screen="Scouting", key=key, **fields)
        send("seasonEnd")
        advance_market(send)
        board = send("draft")
        rookie = None
        while board.get("phase") == "Draft":
            pool = pickable(board)
            round_number = int(re.search(r"Round (\d+)", board["subtitle"]).group(1))
            scouted = [row for row in pool if row["key"] in roles]
            if rookie is None and round_number >= 2 and scouted:
                pick = next((r for r in scouted if roles[r["key"]] == "Receiving tight end"), scouted[0])
                rookie = int(pick["key"])
                save_json(out / "on-clock.json", {"clock": board["subtitle"], "selected": pick,
                                                  "alternatives": [r for r in scouted if r != pick], "board": pool[:4]})
            else:
                pick = choose(pool, ("CB", "EDGE", "OT", "S"))
            board = send("pick", key=pick["key"], screen="Scouting")
        if rookie is None:
            raise RuntimeError("The two documented seeds produce a scouted tight end at pick 61.")
        game = read_career(save, include_history=False)
        club = game["clubs"][game["userClub"]]
        veteran = next(p["id"] for p in club["players"] if p["position"] == "TE" and p["id"] != rookie)
        cutdown = send("finishPreseason")
        for player in (rookie, veteran):
            row = next(r for r in cutdown["rows"] if r["key"] == str(player))
            if row["cells"][2] == "Release":
                cutdown = send("protect", key=str(player), screen="Cutdown")
        send("camp")
        send("next")
        shutil.copyfile(save, out / "opening.career")
        save_json(out / "ids.json", {"rookie": rookie, "veteran": veteran, "team": club["id"]})
        return career, rookie, veteran


def follow(engine, out, arm, career, rookie, veteran, years):
    folder = out / arm
    folder.mkdir()
    save = folder / (career + ".career")
    shutil.copyfile(out / "opening.career", save)
    player = rookie if arm == "rookie" else veteran
    with session(engine, folder, career) as send:
        page = send("view", screen="Roster")
        while next(r for r in page["rows"] if r["key"] == str(player))["cells"][1] != "TE1":
            page = send("raise", key=str(player), screen="Roster")
        for year in range(1, years + 1):
            if year > 1:
                advance_market(send)
                board = send("draft")
                while board.get("phase") == "Draft":
                    pick = choose(pickable(board), ("OT", "EDGE", "WR", "CB"))
                    board = send("pick", key=pick["key"], screen="Scouting")
                send("finishPreseason")
                send("camp")
                send("next")
            for _ in range(4):
                send("week")
            send("seasonEnd")
            shutil.copyfile(save, folder / f"year-{year}.career")
            game = read_career(save, include_history=False)
            roster = send("view", screen="Roster")
            for key in (rookie, veteran):
                report = next((r.get("reports") for r in roster["rows"] if r["key"] == str(key)), None)
                save_json(folder / f"year-{year}-{key}.json",
                          {"line": game["statistics"].get(str(key)), "reports": report,
                           "injuries": game.get("injuriesByPlayer", {}).get(str(key), [])})


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seed", type=int, choices=(94211, 94223), default=94223)
    parser.add_argument("--years", type=int, choices=(1, 2, 3), default=3)
    args = parser.parse_args()
    destination = args.output.resolve()
    destination.mkdir(parents=True, exist_ok=True)
    if any(destination.iterdir()):
        parser.error("Use an empty output directory to preserve earlier careers.")
    engine_path = args.engine.resolve(strict=True)
    selected = draft_and_camp(engine_path, destination, args.seed)
    for chart in ("rookie", "veteran"):
        follow(engine_path, destination, chart, *selected, args.years)
