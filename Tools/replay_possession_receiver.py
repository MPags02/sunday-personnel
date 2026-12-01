"""Draft a possession receiver on day three from the next real offseason in the cohort."""

import argparse
import json
from pathlib import Path
import re
import shutil

from replay_tight_end_careers import advance_market, pickable, read_career, session


def play(engine, case):
    save = case / "staff/season-1.career"
    career = read_career(save, include_history=False)["id"]
    out = case / "possession"
    out.mkdir()
    checkpoint = out / (career + ".career")
    shutil.copyfile(save, checkpoint)
    with session(engine, out, career) as send:
        advance_market(send)
        board = send("draft")
        chosen = None
        while board.get("phase") == "Draft":
            room = pickable(board)
            number = int(re.search(r"Round (\d+)", board["subtitle"]).group(1))
            if number >= 5 and chosen is None:
                picked = next(r for r in room if r["scouting"]["position"] == "WR")
                chosen = picked["key"]
                board = send(
                    "boardRole",
                    key=chosen,
                    option="Possession receiver",
                    screen="Scouting",
                )
                board = send(
                    "film", key=chosen, option="Possession receiver", screen="Scouting"
                )
                picked = next(r for r in pickable(board) if r["key"] == chosen)
                (out / "college.json").write_text(
                    json.dumps(
                        {
                            "clock": board["subtitle"],
                            "report": picked["scouting"],
                            "id": chosen,
                        },
                        ensure_ascii=False,
                    ),
                    encoding="utf8",
                )
            else:
                picked = next(
                    (r for r in room if r["scouting"]["position"] in ("S", "LB", "DT")),
                    room[0],
                )
            board = send("pick", key=picked["key"], screen="Scouting")
        send("finishPreseason")
        send("camp")
        send("next")
        roster = send("view", screen="Roster")
        row = next(r for r in roster["rows"] if r["key"] == chosen)
        while row["cells"][1] not in ("WR1", "WR2"):
            roster = send("raise", key=chosen, screen="Roster")
            row = next(r for r in roster["rows"] if r["key"] == chosen)
        send("seasonEnd")
        shutil.copyfile(checkpoint, out / "rookie.career")
        state = read_career(checkpoint, include_history=False)
        print(
            row["cells"][0],
            chosen,
            state["statistics"].get(chosen, {}).get("film", {}).get("receivingDepth"),
            flush=True,
        )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("case", type=Path)
    args = cli.parse_args()
    play(args.engine.resolve(), args.case.resolve())
