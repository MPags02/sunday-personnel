"""Replay the two real draft boards, four rookie seasons and saved tackle reports."""
import argparse
from collections import Counter
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import choose, pickable, prospects, read_career, save_json, session

FOX, DENNIS = "3027260", "3027129"
SUBJECTS = (FOX, DENNIS)
PASS = "Pass protector"


def row(page, key):
    return next(item for item in page["rows"] if item["key"] == key)


def study(send, board, key, *, advance=False):
    board = send("boardRole", screen="Scouting", key=key, option=PASS)
    for method, visit in (("film", "Game film"), ("workout", "Position workout")):
        current = row(board, key)
        if any(v["method"] == visit and (method != "film" or v.get("roleName") == PASS)
               for v in current["scouting"]["visits"]):
            continue
        if advance and not any(a["code"] == method for a in current["actions"]):
            send("week")
        board = send(method, screen="Scouting", key=key, **({"option": PASS} if method == "film" else {}))
    return board


def prepare(engine, output, club):
    folder = output / f"club{club}"
    folder.mkdir()
    with session(engine, folder) as send:
        jobs = send("new", seed=106724)
        career = jobs["careerID"]
        save = folder / (career + ".career")
        send("job", key=str(club))
        board = send("view", screen="Scouting")
        ranks = {42, 66, 67, 68, 69, 81, 106, 115}
        targets = [p for p in prospects(board) if p["scouting"]["position"] == "OT" and p["scouting"]["rank"] in ranks]
        for prospect in targets:
            board = study(send, board, prospect["key"], advance=True)
        send("seasonEnd")
        retention = send("retention")
        if not retention.get("phase"):
            send("job", key=retention["rows"][0]["key"])
        send("freeAgency")
        for _ in range(6):
            send("resolve")
        clock = send("draft")
        first = choose(pickable(clock), ("WR", "CB"))
        board = send("pick", screen="Scouting", key=first["key"])
        for key in SUBJECTS:
            assert any(p["key"] == key for p in pickable(board))
    shutil.copyfile(save, folder / "pick.career")
    return career, folder / "pick.career"


def play(engine, output, club, career, original, subject):
    folder = output / f"{club}-{subject}"
    folder.mkdir()
    save = folder / (career + ".career")
    shutil.copyfile(original, save)
    with session(engine, folder, career) as send:
        board = send("view", screen="Scouting")
        for key in SUBJECTS:
            board = study(send, board, key)
        save_json(folder / "board.json", {"date": board["subtitle"], "choices": [row(board, key) for key in SUBJECTS]})
        board = send("pick", screen="Scouting", key=subject)
        while board.get("phase") == "Draft":
            choice = choose(pickable(board), ("CB", "WR", "LB"))
            board = send("pick", screen="Scouting", key=choice["key"])
        cut = send("finishPreseason")
        if row(cut, subject)["cells"][2] == "Release":
            send("protect", screen="Cutdown", key=subject)
        send("camp")
        send("next")
        roster = send("view", screen="Roster")
        while (rank := int(row(roster, subject)["cells"][1][2:])) != 2:
            roster = send("raise" if rank > 2 else "lower", screen="Roster", key=subject)
        opening = read_career(save, include_history=False)
        own = opening["userClub"]
        save_json(folder / "opening-club.json", opening["clubs"][own])
        weeks, totals, quarterbacks = set(), Counter(), {}
        for _ in range(18):
            send("week")
            data = read_career(save, include_history=False)
            game = data.get("latestGame", {})
            stamp = game.get("playedFixture", {}).get("scheduled", {})
            week = stamp.get("week")
            if not week or week in weeks or stamp["year"] != 2027:
                continue
            weeks.add(week)
            events = [e for e in game["events"] if e["offenseID"] == own and e.get("pass")]
            totals["chartedDropbacks"] += len(events)
            totals["teamSacks"] += sum(e["kind"] == "sack" for e in events)
            totals["teamPressures"] += sum(e["pass"]["pressured"] for e in events)
            for passer in data["clubs"][own]["players"]:
                line = game["players"].get(str(passer["id"]))
                if passer["position"] != "QB" or not line:
                    continue
                qb = quarterbacks.setdefault(passer["name"], Counter())
                for stat in ("attempts", "completions", "passYards", "sacksTaken", "passTD", "interceptions"):
                    qb[stat] += line.get(stat, 0)
        assert len(weeks) == 17, weeks
        send("seasonEnd")
    with session(engine, folder, career) as send:
        closed = row(send("view", screen="Roster"), subject)
    result = {"rookie": closed["cells"], "card": closed["reports"]["seasonStats"],
              "club": opening["clubs"][own]["name"], "scheme": opening["clubs"][own]["plan"]["offense"],
              "regularGames": len(weeks), "team": totals, "quarterbacks": quarterbacks}
    save_json(folder / "reopened.json", result)
    print(result, flush=True)


def defenses(original, output):
    clubs = read_career(original, include_history=False)["clubs"]
    candidates = []
    for club in clubs:
        edges = [p for p in club["players"] if p["position"] == "EDGE" and p["weeksOut"] == 0]
        if club["id"] in (2, 31) or len(edges) < 2:
            continue
        edge = edges[0]
        width = edge["style"]["vertical"]
        speed = edge["skills"]["speed"] - edge["skills"]["power"]
        candidates.append((width * max(0, min(1, 0.5 + speed / 40)), width, club))
    tight = min((item for item in candidates if item[1] < 0.2), key=lambda item: item[0])
    wide = max((item for item in candidates if item[1] > 0.75), key=lambda item: item[0])
    save_json(output / "tight-defense.json", tight[2])
    save_json(output / "wide-defense.json", wide[2])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path, help="New directory for private careers and reports")
    args = parser.parse_args()
    engine, output = args.engine.resolve(), args.output.resolve()
    output.mkdir()
    for club in (2, 31):
        career, original = prepare(engine, output, club)
        if club == 2:
            defenses(original, output)
        for subject in SUBJECTS:
            play(engine, output, club, career, original, subject)


if __name__ == "__main__":
    main()
