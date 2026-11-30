"""Replay Blue Ridge's 2027 prospect decisions and reopen the rookie files."""
from contextlib import contextmanager
from pathlib import Path
import argparse
import json
import os
import shutil
import subprocess

from audit_simulation import read_career


PROSPECTS = {
    "3027191": "Pass rusher", "3027269": "Pass rusher",
    "3027043": "In-line blocker", "3027070": "In-line blocker",
    "3027091": "Power runner", "3027257": "Power runner",
}


@contextmanager
def session(executable, saves, career_id=None):
    with subprocess.Popen([str(executable)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          encoding="utf-8", creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                          env={**os.environ, "SUNDAY_PERSONNEL_SAVES": str(saves)}) as process:
        def send(action, **fields):
            process.stdin.write(json.dumps({"action": action, **fields}) + "\n")
            process.stdin.flush()
            response = json.loads(process.stdout.readline())
            if response.get("error"):
                raise ValueError(f"{action}, {fields}: {response['error']}")
            return response

        try:
            if career_id:
                send("load", key=career_id)
            yield send
        finally:
            process.stdin.close()


def board_row(page, key):
    return next(row for row in page["rows"] if row["key"] == key)


def files(send, save, tracked):
    game = read_career(save, include_history=False)
    pages, result = {}, {}
    for club in game["clubs"]:
        for person in club["players"]:
            key = str(person["id"])
            if key not in tracked:
                continue
            screen = "Roster" if club["id"] == game["userClub"] else f"Club/{club['id']}"
            if screen not in pages:
                pages[screen] = send("view", screen=screen)
            player = board_row(pages[screen], key)
            line = game.get("statistics", {}).get(key, {})
            result[key] = {
                "name": person["name"], "club": club["name"], "depth": player["cells"][1],
                "draft_file": player.get("reports", {}).get("draftOverview"),
                "line": line,
            }
    return result


def replay(executable, folder, front_trial):
    saves = folder / "saves"
    saves.mkdir()
    report = {"seed": 69347, "prospects": {}, "picks": []}
    front_roles = {
        "edge": {"3027191": "Run defender", "3027269": "Run defender"},
        "interior": {"3027261": "Run defender", "3027104": "Pass rusher"},
    }.get(front_trial, {})
    tracked = PROSPECTS.keys() | front_roles.keys()
    with session(executable, saves) as send:
        jobs = send("new", seed=report["seed"])
        career_id = jobs["careerID"]
        save = saves / (career_id + ".career")
        send("job", key=jobs["rows"][0]["key"])
        board = send("view", screen="Scouting")
        shutil.copyfile(save, folder / "unscouted.career")
        for key, role in PROSPECTS.items():
            board = send("boardRole", key=key, option=role, screen="Scouting")
            report["prospects"][key] = {"role": role, "before": board_row(board, key)["scouting"]}
            for method in ("workout", "film", "interview"):
                if not any(a["code"] == method for a in board_row(board, key)["actions"]):
                    send("week")
                    board = send("view", screen="Scouting")
                fields = {"option": role} if method == "film" else {}
                board = send(method, key=key, screen="Scouting", **fields)
                report["prospects"][key][method] = board_row(board, key)["scouting"]
            board = send("pin", key=key, screen="Scouting")
        for key, role in front_roles.items():
            board = send("boardRole", key=key, option=role, screen="Scouting")
            if not any(a["code"] == "film" and a.get("option") == role
                       for a in board_row(board, key)["actions"]):
                send("week")
            board = send("film", key=key, option=role, screen="Scouting")
            report["prospects"].setdefault(key, {})["refiled_film"] = board_row(board, key)["scouting"]
    shutil.copyfile(save, folder / "filed.career")

    with session(executable, saves, career_id) as send:
        send("seasonEnd")
        review = send("retention")
        if not review.get("phase"):
            send("job", key=review["rows"][0]["key"])
        send("freeAgency")
        for _ in range(6):
            send("resolve")
        board = send("draft")
        while board["phase"] == "Draft":
            pick = board["rows"][0]
            if not report["picks"]:
                first_choice = "3027261" if front_trial == "interior" else "3027091"
                pick = next((r for r in board["rows"] if r["key"] == first_choice), pick)
                report["first_choice"] = {"key": first_choice, "available": pick["key"] == first_choice}
            report["picks"].append({"key": pick["key"], "name": pick["scouting"]["name"], "clock": board["subtitle"]})
            board = send("pick", key=pick["key"], screen="Scouting")
        report["camp"] = files(send, save, tracked)
        send("finishPreseason")
        send("camp")
        send("next")
    shutil.copyfile(save, folder / "rookie-opening.career")

    with session(executable, saves, career_id) as send:
        report["opening"] = files(send, save, tracked)
        for _ in range(8):
            send("week")
    shutil.copyfile(save, folder / "week-8.career")

    with session(executable, saves, career_id) as send:
        report["week8"] = files(send, save, tracked)
        send("seasonEnd")
    shutil.copyfile(save, folder / "rookie-season.career")

    with session(executable, saves, career_id) as send:
        report["season"] = files(send, save, tracked)
    (folder / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path, help="Path to a built PersonnelEngine executable")
    parser.add_argument("output", type=Path, help="New folder for reports and fictional career checkpoints")
    parser.add_argument("--front-trial", choices=("edge", "interior"),
                        help="Study both edges as run defenders or study two tackles and select Cole Fuller at 49")
    args = parser.parse_args()
    if not args.engine.is_file() or args.output.exists():
        parser.error("Provide an existing engine and a new output folder")
    args.output.mkdir()
    replay(args.engine.resolve(), args.output.resolve(), args.front_trial)
