"""Replay Port Union's funded linebacker and safety alternatives from issue 70.

Supply the two Windows engines and either the historical Week 1 .career file
or the seed-generation engine from revision 4034550. The optional output
directory must be new. Its two Week 2 saves can also be used for matched games.
"""
import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

from audit_simulation import advance_offseason, read_career


@contextmanager
def engine(executable, saves):
    process = subprocess.Popen(
        [str(executable.resolve())], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        encoding="utf-8", env=dict(os.environ, SUNDAY_PERSONNEL_SAVES=str(saves.resolve())),
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    def play(action, **params):
        process.stdin.write(json.dumps({"action": action, **params}) + "\n")
        process.stdin.flush()
        message = json.loads(process.stdout.readline())
        if message.get("error"):
            raise RuntimeError(f"{action} failed: {message['error']}")
        return message
    try:
        yield play
    finally:
        process.stdin.close()
        process.wait()


def generate(executable, directory):
    with engine(executable, directory) as play:
        jobs = play("new", seed=41827)
        season = play("job", key=jobs["rows"][0]["key"])
        career_id = jobs["careerID"]
        for year in range(season["year"], 2043):
            for _ in range(18):
                play("week")
            play("seasonEnd")
            advance_offseason(play, career_id, year)
    return directory / (career_id + ".career")


def summarize(game, targets):
    market = game["market"]
    result = {}
    for name, player_id in targets.items():
        key = str(player_id)
        club = next((c["name"] for c in game["clubs"] if any(p["id"] == player_id for p in c["players"])), None)
        signed = market["signings"].get(key, {})
        if signed.get("year") != game["year"]:
            signed = {}
        terms = signed.get("terms", {})
        line = game.get("teamStatistics", {}).get("5", {}).get(key, {})
        result[name] = {"id": player_id, "active_club": club, "signed_week": signed.get("week"),
                        "annual_thousands": terms.get("originalAnnual"),
                        "guaranteed_thousands": terms.get("guaranteed"),
                        "released_player_id": signed.get("releasedPlayerID"),
                        "club_snaps": line.get("snaps", 0), "special_snaps": line.get("specialSnaps", 0)}
    return result


def replay(executable, source, root, label, targets, career_id):
    live = root / label
    live.mkdir()
    path = live / (career_id + ".career")
    shutil.copyfile(source, path)
    with engine(executable, live) as play:
        play("load", key=path.stem)
        play("week")
    first = live / "after-week-one"
    first.mkdir()
    shutil.copyfile(path, first / path.name)
    out = {"week_one": summarize(read_career(path, include_history=False), targets)}
    with engine(executable, live) as play:
        play("load", key=path.stem)
        play("seasonEnd")
    out["season_end"] = summarize(read_career(path, include_history=False), targets)
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original_engine", type=Path)
    parser.add_argument("second_offer_engine", type=Path)
    choose = parser.add_mutually_exclusive_group(required=True)
    choose.add_argument("--source", type=Path, help="Port Union's original 2043 Week 1 .career file")
    choose.add_argument("--generate-with", type=Path, help="Historical seed-generation engine at 4034550")
    parser.add_argument("--out", type=Path, help="Keep the Week 2 and completed season .career files")
    args = parser.parse_args()
    with TemporaryDirectory() as temp:
        root = args.out or Path(temp)
        if args.out:
            root.mkdir(parents=True, exist_ok=False)
        source = args.source
        if args.generate_with:
            initial = root / "initial"
            initial.mkdir()
            source = generate(args.generate_with, initial)
        initial = read_career(source, include_history=False)
        if (initial["year"], initial["week"]) != (2043, 1):
            raise ValueError("Expected the untouched start of the 2043 regular season")
        names = {"Nathan Banks", "Kareem Lee", "Rafael Burns"}
        players = initial["market"]["freeAgents"] + initial["clubs"][5]["players"]
        targets = {p["name"]: p["id"] for p in players if p["name"] in names}
        if targets.keys() != names:
            raise ValueError(f"This save has different players: {targets}")
        for label, executable in [("original", args.original_engine), ("second-offer", args.second_offer_engine)]:
            print(json.dumps({label: replay(executable, source, root, label, targets, initial["id"])}), flush=True)


if __name__ == "__main__":
    main()
