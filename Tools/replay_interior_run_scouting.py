"""Follow the four live 2027 Columbia Narrows DT2 alternatives in a private save directory.

python Tools/replay_interior_run_scouting.py PATH/PersonnelEngine.exe EMPTY_OUTPUT
The game advances all 17 fixtures. Player identities here belong to seed 98242 on e3d1bcd.
The exported opening matchup also drives Experiments/InteriorRunRecognition/main.swift.
"""
import argparse
from pathlib import Path
import shutil

from replay_tight_end_careers import choose, pickable, read_career, save_json, session


SUBJECTS = {"retain": 1935, "sign": 332, "draft-Ross": 3027155, "draft-Lewis": 3027087}


def player(page, player_id):
    return next(row for row in page["rows"] if row["key"] == str(player_id))


def play_arm(engine, out, original, career, arm, subject):
    folder = out / arm
    folder.mkdir()
    save = folder / (career + ".career")
    shutil.copyfile(original, save)
    with session(engine, folder, career) as send:
        send("tag", screen="Roster", key="1932")
        if arm == "retain":
            send("extend", screen="Roster", key=str(subject), years=2, annual=11150,
                 guaranteed=14000, option="Even")
        send("freeAgency")
        if arm == "sign":
            save_json(folder / "before-signing.json", player(send("view", screen="Free agents"), subject))
            send("offer", screen="Free agents", key=str(subject), years=2, annual=14800,
                 guaranteed=27000, option="Even")
        for _ in range(6):
            send("resolve")
        board = send("draft")
        if arm.startswith("draft-"):
            for role in ("Run defender", "Pass rusher"):
                for name, pick in (("Ross", 3027155), ("Lewis", 3027087)):
                    board = send("boardRole", screen="Scouting", key=str(pick), option=role)
                    board = send("film", screen="Scouting", key=str(pick), option=role)
                    save_json(folder / f"{name}-{role}.json", player(board, pick))
            send("boardRole", screen="Scouting", key=str(subject), option="Run defender")
            shutil.copyfile(save, folder / "before-pick.career")
            board = send("pick", screen="Scouting", key=str(subject))
        while board.get("phase") == "Draft":
            later = choose(pickable(board), ("WR", "TE", "S", "OT"))
            board = send("pick", screen="Scouting", key=later["key"])
        cut = send("finishPreseason")
        if player(cut, subject)["cells"][2] == "Release":
            send("protect", screen="Cutdown", key=str(subject))
        send("camp")
        send("next")
        board = send("view", screen="Roster")
        while (rank := int(player(board, subject)["cells"][1][2:])) != 2:
            board = send("raise" if rank > 2 else "lower", screen="Roster", key=str(subject))
        save_json(folder / "opening-card.json", player(board, subject))
        shutil.copyfile(save, folder / "opening-day.career")
        opening = read_career(save, include_history=False)
        own = opening["userClub"]
        games = {}
        for _ in range(18):
            send("week")
            data = read_career(save, include_history=False)
            game = data.get("latestGame", {})
            stamp = game.get("playedFixture", {}).get("scheduled", {})
            week = stamp.get("week")
            if not week or week in games or stamp["year"] != 2027:
                continue
            opponent = game["awayID"] if game["homeID"] == own else game["homeID"]
            if week == 1:
                save_json(folder / "matchup.json", {"offense": opening["clubs"][opponent],
                                                    "defense": opening["clubs"][own]})
            names = {p["id"]: p["name"] for club in data["clubs"] for p in club["players"]}
            events = []
            for event in game["events"]:
                if event["offenseID"] != opponent or subject not in event.get("defensiveUnit", []):
                    continue
                contact = event.get("runRead", {}).get("firstContact", {})
                if contact.get("defenderID") != subject or "block" not in contact:
                    continue
                events.append({"event": event["id"], "carrier": names.get(event.get("carrierID")),
                               "blocker": names.get(contact["block"]["blockerID"]), "contact": contact,
                               "yards": event["yards"]})
            games[week] = {"opponent": data["clubs"][opponent]["name"], "line": game["players"].get(str(subject)),
                           "namedHandoffs": events}
        if len(games) != 17:
            raise ValueError(f"Expected 17 regular fixtures, got {len(games)}")
        save_json(folder / "regular-season.json", games)
        send("seasonEnd")
    with session(engine, folder, career) as send:
        save_json(folder / "season-card.json", player(send("view", screen="Roster"), subject))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir()
    engine = args.engine.resolve()
    with session(engine, out) as send:
        jobs = send("new", seed=98242)
        career = jobs["careerID"]
        send("job", key=jobs["rows"][-1]["key"])
        send("seasonEnd")
        send("retention")
        save_json(out / "expiring.json", send("view", screen="Expiring contracts"))
        save_json(out / "incumbents.json", send("view", screen="Roster"))
    original = out / (career + ".career")
    for arm, subject in SUBJECTS.items():
        play_arm(engine, out, original, career, arm, subject)


if __name__ == "__main__":
    main()
