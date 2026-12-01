"""Draft either guard on the genuine third-round clock, put him at OG1, and play every week."""
import argparse
import json
from pathlib import Path
import shutil
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import pickable, read_career, session


def play(executable, league, name):
    picks = json.loads((league / "visits.json").read_text(encoding="utf8"))
    key = next(key for key, values in picks["pairs"].items() if values["film"]["player"] == name)
    original = league / "on-clock.career"
    state = read_career(original, include_history=False)
    club = state["userClub"]
    folder = Path(tempfile.mkdtemp(prefix="rookie-" + key + "-", dir=league))
    save = folder / (state["id"] + ".career")
    shutil.copyfile(original, save)
    def member(page):
        return next(row for row in page["rows"] if row["key"] == key)
    with session(executable, folder, state["id"]) as send:
        board = send("pick", key=key, screen="Scouting")
        while board.get("phase") == "Draft":
            pool = pickable(board)
            pick = next((r for r in pool if r["scouting"]["position"] in ("WR", "CB", "LB")), pool[0])
            board = send("pick", key=pick["key"], screen="Scouting")
        camp = member(send("finishPreseason"))
        if camp["cells"][2] != "Keep":
            send("protect", key=key, screen="Cutdown")
        send("camp")
        send("next")
        pro = member(send("view", screen="Roster"))
        default = pro["cells"][1]
        while any(a["code"] == "raise" for a in pro.get("actions", [])):
            pro = member(send("raise", key=key, screen="Roster"))
        assert pro["cells"][1] == "OG1"
    with session(executable, folder, state["id"]) as send:
        assert member(send("view", screen="Roster"))["cells"][1] == "OG1"
        weeks = []
        for week in range(1, 19):
            send("week")
            state = read_career(save, include_history=False)
            fixture = next((g for g in state["schedule"] if g["week"] == week and club in (g["home"], g["away"])), None)
            if not fixture: continue
            box = state["latestGame"]
            assert (box["homeID"], box["awayID"]) == (fixture["home"], fixture["away"])
            weeks.append({"week": week, "opponent": fixture["home"] if club == fixture["away"] else fixture["away"],
                          "score": [box["homePoints"], box["awayPoints"]]})
        row = member(send("view", screen="Roster"))
        line = state["teamStatistics"][str(club)].get(key, {})
        result = {"name": name, "club": picks["club"], "pick": picks["clock"], "default": default,
                  "opening": pro["cells"][1], "games": weeks, "line": line, "draft": row["reports"]["draftOverview"],
                  "statsOnCard": row.get("stats"), "detail": row["detail"]}
        assert len(weeks) == 17 and line["film"]["assignments"]["blocks"] > 0
        (league / ("rookie-" + key + ".json")).write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf8")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("league", type=Path)
    cli.add_argument("name")
    args = cli.parse_args()
    play(args.engine.resolve(), args.league.resolve(), args.name)
