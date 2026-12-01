"""Run Bayou's three legal spending choices on independent copies of a complete save."""
import argparse
import json
import lzma
import os
from pathlib import Path
import runpy
import shutil
import tempfile

here = Path(__file__).resolve().parent
runtime = runpy.run_path(str(here.parents[2] / "Windows/test-offer-comparison.py"))
read = runtime["read_career"]


def play(executable, arm, output):
    output.mkdir(parents=True, exist_ok=True)
    books = output / "gamebooks"
    books.mkdir(exist_ok=True)
    os.environ["BAYOU_MARKET_TRIAL"] = arm
    os.environ["BAYOU_MARKET_GAMEBOOKS"] = str(books.resolve())
    with tempfile.TemporaryDirectory() as name:
        private = Path(name)
        raw = private / "initial"
        with lzma.open(here / "bayou-2030-before-bids.career.xz") as source, raw.open("wb") as target:
            shutil.copyfileobj(source, target)
        opening = read(raw, include_history=False)
        working = raw.rename(private / (opening["id"] + ".career"))
        before = {p["id"] for p in opening["clubs"][8]["players"]}
        assert opening["year"] == 2029 and opening["market"]["round"] == 1
        with runtime["engine"](executable, private) as send:
            send("load", key=working.stem)
            for round in range(1, 7):
                send("resolve")
                if round == 1:
                    state = read(working, include_history=False)
                    ledger = state["market"]["contracts"]
                    additions = {p["name"]: ledger[str(p["id"])] for p in state["clubs"][8]["players"] if p["id"] not in before}
                    (output / "first-round-commitments.json").write_text(json.dumps(additions, indent=2), encoding="utf8")
                send("load", key=working.stem)
            page = send("draft")
            while page["phase"] == "Draft":
                page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
            send("finishPreseason")
            send("camp")
            send("next")
            send("seasonEnd")
            send("load", key=working.stem)
        shutil.copyfile(working, output / ("season-end-" + working.name))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("arm", choices=["control", "planned", "one-year"])
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    play(args.engine, args.arm, args.output)
