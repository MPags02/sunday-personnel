"""Generate untouched Windows free-agent markets from a season of actual results."""
import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, save_json, session


def play(engine, root, seed):
    folder = root / str(seed)
    folder.mkdir(parents=True, exist_ok=False)
    with session(engine, folder) as send:
        jobs = send("new", seed=seed)
        career = jobs["careerID"]
        send("job", key=jobs["rows"][-1]["key"])
        send("seasonEnd")
        result = send("retention")
        if not result.get("phase"):
            send("job", key=result["rows"][0]["key"])
        send("freeAgency")
    with session(engine, folder, career) as send:
        board = send("view", screen="Free agents")
    state = read_career(folder / (career + ".career"), include_history=False)
    last = state["market"]["lastSeason"]
    collection = []
    for row in board["rows"]:
        split = last.get(row["key"], {}).get("returnBreakdown", {})
        punts = split.get("punts", {})
        kicks = split.get("kickoffs", {})
        if punts.get("attempts", 0) >= 8 or kicks.get("attempts", 0) >= 15:
            collection.append({"id": int(row["key"]), "card": row["cells"], "punts": punts, "kicks": kicks})
    save_json(folder / "experienced-returns.json", collection)
    print(seed, state["clubs"][state["userClub"]]["name"], career, len(collection), "returners")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("seeds", type=int, nargs="+")
    args = parser.parse_args()
    for seed in args.seeds:
        play(args.engine.resolve(), args.output.resolve(), seed)
