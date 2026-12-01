"""Finish an untouched retention checkpoint and save its real Week 1 for paired field trials."""
from argparse import ArgumentParser
from pathlib import Path
import runpy
import shutil


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("spring", type=Path)
    parser.add_argument("target", type=Path)
    args = parser.parse_args()
    args.target.mkdir(parents=True)
    career = args.target / args.spring.name
    shutil.copyfile(args.spring, career)
    game = runpy.run_path(str(Path(__file__).resolve().parents[3] / "Windows/test-offer-comparison.py"))
    with game["engine"](args.engine, args.target) as send:
        page = send("load", key=career.stem)
        if not isinstance(game["read_career"](career, include_history=False).get("userClub"), int):
            send("job", key=page["rows"][0]["key"])
        send("freeAgency")
        for _ in range(6):
            send("resolve")
        page = send("draft")
        while page["phase"] == "Draft":
            page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
        send("finishPreseason")
        send("camp")
        send("next")
