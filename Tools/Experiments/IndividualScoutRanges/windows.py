"""Study actual college movement film and cross-check the same players in workouts."""
import argparse
import json
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import advance_market, pickable, session


def report(page, key, label):
    row = next(row for row in page["rows"] if row["key"] == key)
    player = row["scouting"]
    return {"player": player["name"], "role": player["brief"], "skills": next(r for r in player["ratings"] if r["label"] == label),
            "rank": player["rank"], "visits": player["visits"]}


def play(engine, dest, seed, names, position, target_round):
    role, skill = ("Pass rusher", "Closing speed") if position == "DT" else ("Movement blocker", "Movement speed")
    dest.mkdir(parents=True, exist_ok=False)
    files = dest / "saves"
    files.mkdir()
    with session(engine, files) as send:
        jobs = send("new", seed=seed)
        club = jobs["rows"][0]
        identity = jobs["careerID"]
        send("job", key=club["key"])
        board = send("view", screen="Scouting")
        pair = [next(row["key"] for row in board["rows"] if row["scouting"]["name"] == name) for name in names]
        output = {"seed": seed, "club": club["cells"][0], "pairs": {}, "position": position}
        for key in pair:
            board = send("boardRole", key=key, screen="Scouting", option=role)
            original = report(board, key, skill)
            assert "low" not in original["skills"]
            board = send("film", key=key, screen="Scouting", option=role)
            output["pairs"][key] = {"film": report(board, key, skill)}
        send("week")
        for key in pair:
            view = send("workout", key=key, screen="Scouting")
            output["pairs"][key]["withWorkout"] = report(view, key, skill)
        send("seasonEnd")
        advance_market(send)
        board = send("draft")
        while True:
            pool = pickable(board)
            ids = {r["key"] for r in pool}
            if not all(key in ids for key in pair): break
            shutil.copyfile(files / (identity + ".career"), dest / "on-clock.career")
            output["clock"] = board["subtitle"]
            for key in pair:
                output["pairs"][key]["onClock"] = report(board, key, skill)
                assert output["pairs"][key]["onClock"]["skills"] == output["pairs"][key]["withWorkout"]["skills"]
            if f"Round {target_round}," in board["subtitle"]: break
            pick = next(r for r in pool if r["scouting"]["position"] in ("WR", "LB", "CB") and r["key"] not in pair)
            board = send("pick", screen="Scouting", key=pick["key"])
    assert (dest / "on-clock.career").exists()
    (dest / "visits.json").write_text(json.dumps(output, indent=2, ensure_ascii=False) + "\n", encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("seed", type=int)
    parser.add_argument("position")
    parser.add_argument("names", nargs=2)
    parser.add_argument("--round", dest="target_round", type=int, default=3)
    args = parser.parse_args()
    play(args.engine.resolve(), args.directory.resolve(), args.seed, args.names, args.position, args.target_round)
