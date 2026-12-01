"""Compare the film of a filed career through two Windows engines without modifying the input."""
import argparse
from pathlib import Path
import shutil
import tempfile

from signed_returns import engine, read_career


def read_film(exe, original, target):
    target.mkdir()
    shutil.copy2(original, target / original.name)
    data = read_career(original, include_history=True)
    with engine(exe.resolve(), target.resolve()) as send:
        send("load", key=original.stem)
        navigation = send("view", screen="Archive")
        film = {}
        for row in navigation["rows"]:
            game = int(row["key"])
            entry = next(e for e in data["filmArchive"] if e["year"] * 1000 + e["fixture"] == game)
            picks = {str(p["id"]) for p in entry["plays"] if p["kind"] == "interception"}
            if not picks:
                continue
            page = send("view", screen="Archive/" + str(game))
            for item in page["rows"]:
                if item["key"] in picks:
                    film[game, item["key"]] = item
        latest = send("view", screen="Film")
        for p in data["latestGame"]["events"]:
            if p["kind"] == "interception":
                key = str(p["id"])
                film["latest", key] = next(r for r in latest["rows"] if r["key"] == key)
    return film


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("public_engine", type=Path)
    parser.add_argument("candidate_engine", type=Path)
    parser.add_argument("original", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        baseline = read_film(args.public_engine, args.original, root / "before")
        candidate = read_film(args.candidate_engine, args.original, root / "after")
        assert baseline and baseline == candidate
        print(f"{len(baseline)} unchanged interception film entries in {len({k[0] for k in baseline})} views")
