"""Collect real pre- and post-retention checkpoints without changing an existing career."""
from argparse import ArgumentParser
from pathlib import Path
import shutil
import runpy


def play(engine, seed, seasons, root):
    helpers = runpy.run_path(str(Path(__file__).resolve().parents[3] / "Windows/test-offer-comparison.py"))
    live = root / "live"
    live.mkdir(parents=True)
    with helpers["engine"](engine, live) as send:
        page = send("new", seed=seed)
        career = live / (page["careerID"] + ".career")
        send("job", key=page["rows"][0]["key"])
        for _ in range(seasons):
            send("seasonEnd")
            year = helpers["read_career"](career, include_history=False)["year"]
            def snapshot(label):
                destination = root / f"{year}-{label}"
                destination.mkdir()
                shutil.copy2(career, destination / career.name)
            snapshot("review")
            page = send("retention")
            snapshot("retention")
            spring = helpers["read_career"](career, include_history=False)
            if not isinstance(spring.get("userClub"), int):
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


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("seed", type=int)
    parser.add_argument("seasons", type=int)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    play(args.engine, args.seed, args.seasons, args.directory)
