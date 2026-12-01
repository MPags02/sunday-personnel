"""Follow the next real season from the exact #119 case, with both spring engines.

Use seed 95173's 2027-end.career and player 3104. This comparison permits games,
injuries and coaching decisions to diverge after each engine runs the same spring.
"""
import argparse
import json
from pathlib import Path
import shutil

from compare_practice_development import players
from replay_tight_end_careers import choose, pickable, read_career, session


def observe(game, keys):
    league = players(game)
    return [{"id": key, "name": league[key][1]["name"], "position": league[key][1]["position"],
             "club": league[key][0], "medical": league[key][1]["weeksOut"],
             "skills": league[key][1]["skills"], "line": game.get("statistics", {}).get(str(key)),
             "injuries": game.get("injuriesByPlayer", {}).get(str(key), [])}
            for key in keys if key in league]


def follow(engine, original, folder, ids):
    folder.mkdir(parents=True)
    career = read_career(original, include_history=False)["id"]
    save = folder / (career + ".career")
    shutil.copyfile(original, save)
    records = {}
    with session(engine, folder, career) as send:
        office = send("retention")
        if not office.get("phase"):
            send("job", key=office["rows"][0]["key"])
        records["spring"] = observe(read_career(save, include_history=False), ids)
        send("freeAgency")
        for _ in range(6):
            send("resolve")
        board = send("draft")
        while board.get("phase") == "Draft":
            pick = choose(pickable(board), ("OT", "EDGE", "WR", "CB"))
            board = send("pick", screen="Scouting", key=pick["key"])
        send("finishPreseason")
        send("camp")
        send("next")
        records["opening"] = observe(read_career(save, include_history=False), ids)
        send("seasonEnd")
        next_season = read_career(save)
        records["season"] = observe(next_season, ids)
        shutil.copyfile(save, folder / "next-season-end.career")
        send("retention")
        records["nextSpring"] = observe(read_career(save), ids)
    (folder / "observed.json").write_text(json.dumps(records, ensure_ascii=False), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("released", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("empty_output", type=Path)
    parser.add_argument("players", type=int, nargs="+")
    args = parser.parse_args()
    out = args.empty_output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("Use an empty output directory.")
    for label, engine in [("released", args.released), ("candidate", args.candidate)]:
        follow(engine.resolve(), args.source.resolve(), out / label, args.players)
