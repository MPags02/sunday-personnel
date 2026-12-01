"""Start with the filed 2030 spring, sign a real player, and reopen both development reviews."""
import argparse
import json
import lzma
import shutil
import tempfile
from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
runtime = runpy.run_path(str(here.parents[2] / "Windows/test-offer-comparison.py"))
read = runtime["read_career"]
cases = {
    "Dixon": (3026164, 39500, 2, 55000), "Malone": (3026188, 26300, 2, 39000),
    "Hall": (3026004, 36500, 3, 76500), "Roberts": (3026263, 23500, 2, 35000),
}


def play(executable, fixture, name, promote):
    player, annual, years, guarantee = cases[name]
    with tempfile.TemporaryDirectory() as temporary:
        directory = Path(temporary)
        original = directory / "initial"
        with lzma.open(fixture) as source, original.open("wb") as target:
            shutil.copyfileobj(source, target)
        disk = original.rename(directory / (read(original, include_history=False)["id"] + ".career"))
        with runtime["engine"](executable, directory) as send:
            send("load", key=disk.stem)
            def row(screen):
                return next(entry for entry in send("view", screen=screen)["rows"] if entry["key"] == str(player))
            before = row("Free agents")
            offer = dict(key=str(player), option="Even", annual=annual, years=years, guaranteed=guarantee)
            assert send("previewTerms", **offer)["offerCheck"]["canSubmit"]
            send("offer", screen="Free agents", **offer)
            send("resolve")
            receipt = row("Bidding results")
            send("load", key=disk.stem)
            assert row("Bidding results")["detail"] == receipt["detail"]
            print(json.dumps({"before": before["cells"], "signing": receipt["detail"]}, ensure_ascii=False))
            if promote:
                action = next(a for a in receipt["actions"] if a["code"] == "placeSigning")
                send("placeSigning", screen="Bidding results", key=str(player), option=action["option"])
                send("load", key=disk.stem)
            for year in range(2):
                for _ in range(5 if year == 0 else 6):
                    send("resolve")
                page = send("draft")
                while page["phase"] == "Draft":
                    page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
                send("finishPreseason")
                send("camp")
                send("next")
                send("seasonEnd")
                end = read(disk, include_history=False)
                line = end["statistics"].get(str(player), {})
                page = send("retention")
                current = read(disk, include_history=False)
                owner = next((c["id"] for c in current["clubs"] if any(p["id"] == player for p in c["players"])), None)
                view = row("Roster")["reports"].get("development") if owner is not None and owner == current.get("userClub") else None
                print(json.dumps({"year": end["year"], "snaps": line.get("snaps", 0), "attempts": line.get("attempts", 0),
                                  "targets": line.get("targets", 0), "ownReview": view}, ensure_ascii=False))
                if year == 0:
                    if current.get("userClub") is None:
                        send("job", key=page["rows"][0]["key"])
                    send("freeAgency")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("fixture", type=Path)
    parser.add_argument("player", choices=cases)
    parser.add_argument("--promote", action="store_true")
    args = parser.parse_args()
    play(args.engine, args.fixture, args.player, args.promote)
