"""From six resolved market rounds, draft normally, accept actual cuts, and follow the signee."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import choose, pickable, read_career, save_json, session


def play(engine, source, output, player, protect):
    output.mkdir(parents=True, exist_ok=False)
    state = read_career(source, include_history=False)
    save = output / (state["id"] + ".career")
    shutil.copyfile(source, save)
    signing = state["market"]["signings"][str(player)]
    buyer = signing["club"]
    with session(engine, output, state["id"]) as send:
        board = send("draft")
        while board.get("phase") == "Draft":
            pick = choose(pickable(board), ("OT", "LB", "OG"))
            board = send("pick", screen="Scouting", key=pick["key"])
        cuts = send("finishPreseason")
        if protect is not None:
            cuts = send("protect", screen="Cutdown", key=str(protect))
        save_json(output / "cuts.json", cuts)
        shutil.copyfile(save, output / "cutdown.career")
        send("camp")
        send("next")
        opening = read_career(save, include_history=False)
        club = opening["clubs"][buyer]
        athlete = next((p for p in club["players"] if p["id"] == player), None)
        rank = None
        if athlete:
            depth = [p["id"] for p in club["players"] if p["position"] == athlete["position"]]
            rank = athlete["position"] + str(depth.index(player) + 1)
        shutil.copyfile(save, output / "opening.career")
        send("seasonEnd")
    with session(engine, output, state["id"]) as send:
        send("view", screen="Roster")
    review = read_career(save)
    week1 = opening["market"]["contracts"].get(str(player))
    line = review["statistics"].get(str(player), {})
    seasons = review.get("playerHistory", {}).get(str(player), [])
    if not line and seasons and seasons[-1]["year"] == review["year"]:
        line = seasons[-1]["line"]
    facts = {k: line[k] for k in ("snaps", "specialSnaps", "targets", "catches", "receivingYards", "returnBreakdown", "puntMuffs") if k in line}
    result = {"player": player, "initialClub": club["name"], "openingRank": rank,
              "openingRoster": len(club["players"]), "openingContract": week1, "year": review["year"],
              "season": facts, "protected": protect}
    print(result)
    save_json(output / "career-result.json", result)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("player", type=int)
    parser.add_argument("--protect", type=int)
    args = parser.parse_args()
    play(args.engine.resolve(), args.source.resolve(), args.output.resolve(), args.player, args.protect)
