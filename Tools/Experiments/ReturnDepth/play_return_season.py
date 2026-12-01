"""Reproduce #140 from a fresh Windows career or play a saved opening in matched arms.

python play_return_season.py prepare ENGINE.exe EMPTY_FOLDER
python play_return_season.py season ENGINE.exe OPENING.career EMPTY_FOLDER [--kr 1610] [--pr 1510]
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import choose, pickable, prospects, read_career, save_json, session

WALDEN, HAYES, BECK, MILLER, RUSSELL = 1510, 1610, 1612, 1643, 3027158
TRACKED = {WALDEN, HAYES, BECK, MILLER, RUSSELL}


def prepare(engine, out):
    with session(engine, out) as send:
        jobs = send("new", seed=111428)
        career = jobs["careerID"]
        save = out / (career + ".career")
        send("job", key=jobs["rows"][-1]["key"])
        board = send("view", screen="Scouting")
        players = [r for r in prospects(board) if r["scouting"]["position"] in ("WR", "CB")
                   and 110 <= r["scouting"]["rank"] <= 145][:4]
        keys = {r["key"] for r in players}
        for player in players:
            row = next(r for r in prospects(board) if r["key"] == player["key"])
            if not any(a["code"] == "workout" for a in row.get("actions", [])):
                send("week")
            send("workout", screen="Scouting", key=player["key"])
            board = send("pin", screen="Scouting", key=player["key"])
        save_json(out / "college.json", [r for r in prospects(board) if r["key"] in keys])
        send("seasonEnd")
        retention = send("retention")
        if not retention.get("phase"):
            send("job", key=retention["rows"][0]["key"])
        send("freeAgency")
        market = send("view", screen="Free agents")
        shutil.copyfile(save, out / "market.career")
        save_json(out / "alternatives.json", [r for r in market["rows"] if r["key"] in {"1510", "1643"}
                                             or "Pedro Carter" in r["cells"]])
        send("offer", screen="Free agents", key=str(WALDEN), years=2, annual=1650, guaranteed=2400, option="Even")
        for _ in range(6):
            send("resolve")
        board = send("draft")
        rookie = None
        while board.get("phase") == "Draft":
            round_number = int(re.search(r"Round (\d+)", board["subtitle"]).group(1))
            avail = pickable(board)
            finalists = [r for r in avail if r["key"] in keys]
            if rookie is None and round_number >= 3 and finalists:
                row = next((r for r in finalists if r["scouting"]["position"] == "CB"), finalists[0])
                rookie = int(row["key"])
                save_json(out / "drafted-player.json", row)
            else:
                row = choose(avail, ("OT", "LB", "OG"))
            board = send("pick", screen="Scouting", key=row["key"])
        cuts = send("finishPreseason")
        for player in sorted(TRACKED):
            row = next((r for r in cuts["rows"] if r["key"] == str(player)), None)
            if row and row["cells"][2] == "Release":
                cuts = send("protect", screen="Cutdown", key=str(player))
        shutil.copyfile(save, out / "cutdown.career")
        send("camp")
        send("next")
        save_json(out / "opening-roster.json", send("view", screen="Roster"))
        shutil.copyfile(save, out / "opening.career")


def run_season(engine, source, out, kr, pr):
    start = read_career(source, include_history=False)
    owner, year, career = start["userClub"], start["year"], start["id"]
    save = out / (career + ".career")
    shutil.copyfile(source, save)
    with session(engine, out, career) as send:
        for duty, player in (("KR", kr), ("PR", pr)):
            if player is not None:
                send("setReturner", screen="Return depth/" + duty, key=str(player), option=duty)
    games = {}
    with session(engine, out, career) as send:
        if kr is not None or pr is not None:
            save_json(out / "saved-choices.json", [send("view", screen="Return depth/" + duty) for duty in ("KR", "PR")])
        for _ in range(18):
            send("week")
            state = read_career(save, include_history=False)
            book = state.get("latestGame", {})
            stamp = book.get("playedFixture", {}).get("scheduled", {})
            week = stamp.get("week")
            if not week or week in games or stamp["year"] != year:
                continue
            events = []
            for index, event in enumerate(book["events"]):
                kickoff = event.get("kickoffPlacement") is not None and event["offenseID"] == owner
                punt = event.get("puntChart", {}).get("receivingClub") == owner
                if not (punt or kickoff):
                    continue
                play = {k: event.get(k) for k in ("id", "kind", "offenseID", "offensiveUnit", "defensiveUnit",
                        "returnerID", "returnYards", "points", "injuredID", "recoveryWeeks", "detail",
                        "puntChart", "kickoffPlacement")}
                play["next"] = next(({k: e.get(k) for k in ("offenseID", "offensiveUnit", "defensiveUnit", "kind")}
                                     for e in book["events"][index+1:] if e.get("personnel")), None)
                events.append(play)
            opponent = book["awayID"] if book["homeID"] == owner else book["homeID"]
            weeks_out = {str(p["id"]): p["weeksOut"] for c in state["clubs"] for p in c["players"] if p["id"] in TRACKED}
            games[week] = {"opponent": state["clubs"][opponent]["name"], "returns": events,
                           "lines": {str(i): book["players"].get(str(i), {}) for i in TRACKED}, "out": weeks_out}
        assert len(games) == 17
        send("seasonEnd")
    with session(engine, out, career) as send:
        roster = send("view", screen="Roster")
        rows = {r["key"]: r for r in roster["rows"] if int(r["key"]) in TRACKED}
        save_json(out / "closed.json", rows)
    save_json(out / "weeks.json", games)
    for row in rows.values():
        print(row["cells"][:2], row["reports"]["seasonStats"][:4])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    prepare_parser = sub.add_parser("prepare")
    season_parser = sub.add_parser("season")
    for command in (prepare_parser, season_parser):
        command.add_argument("engine", type=Path)
        if command == season_parser:
            command.add_argument("opening", type=Path)
            command.add_argument("--kr", type=int)
            command.add_argument("--pr", type=int)
        command.add_argument("out", type=Path)
    args = parser.parse_args()
    args.out.mkdir(parents=True)
    if args.action == "prepare":
        prepare(args.engine.resolve(), args.out.resolve())
    else:
        run_season(args.engine.resolve(), args.opening, args.out.resolve(), args.kr, args.pr)
