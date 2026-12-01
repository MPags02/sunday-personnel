"""Follow the same club through an ordinary future market, then save every official weekly plan."""
import argparse
import json
import os
from pathlib import Path
import shutil
import tempfile
from play_spring import read, runtime


def play(executable, previous, output):
    previous = previous.resolve()
    output.mkdir(parents=True, exist_ok=True)
    books = output / "gamebooks"
    books.mkdir(exist_ok=True)
    state = read(previous, include_history=False)
    os.environ["BAYOU_MARKET_YEAR"] = str(state["year"] + 1)
    os.environ["BAYOU_MARKET_GAMEBOOKS"] = str(books.resolve())
    os.environ["BAYOU_MARKET_TRIAL"] = "control"
    with tempfile.TemporaryDirectory() as name:
        private = Path(name)
        career = Path(shutil.copyfile(previous, private / (state["id"] + ".career")))
        with runtime["engine"](executable, private) as send:
            send("load", key=career.stem)
            opening = send("retention")
            if read(career, include_history=False).get("userClub") is None:
                send("job", key=opening["rows"][0]["key"])
            send("freeAgency")
            for _ in range(6):
                send("resolve")
            page = send("draft")
            while page["phase"] == "Draft":
                page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
            send("finishPreseason")
            send("camp")
            send("next")
            send("seasonEnd")
            send("load", key=career.stem)
        end = read(career, include_history=False)
        lines = {p["name"]: end["statistics"].get(str(p["id"]), {}) for p in end["clubs"][8]["players"]}
        (output / "team-statistics.json").write_text(json.dumps(lines, ensure_ascii=False), encoding="utf8")
        shutil.copyfile(career, output / ("season-end-" + career.name))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ["engine", "career", "output"]:
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    play(args.engine, args.career, args.output)
