"""Read annual contract value and field workload from a season-end career."""
import argparse
import json
from pathlib import Path
import runpy
from statistics import mean, median

read = runpy.run_path(str(Path(__file__).resolve().parents[3] / "Tools/audit_simulation.py"))["read_career"]


def report(file):
    game = read(file, include_history=False)
    market = game["market"]
    groups = {"P": [], "K": []}
    for club in game["clubs"]:
        for player in club["players"]:
            position = player["position"]
            player_id = str(player["id"])
            terms = market["contracts"].get(player_id)
            if position not in groups or not terms:
                continue
            line = game.get("statistics", {}).get(player_id, {})
            punting = line.get("punting", {})
            attempts = punting.get("punts", 0) if position == "P" else line.get("fieldGoalAttempts", 0)
            if attempts < (30 if position == "P" else 12):
                continue
            groups[position].append(dict(id=player["id"], name=player["name"], club=club["id"],
                                         attempts=attempts, annual=terms["originalAnnual"],
                                         tagged=market.get("taggedPlayers", {}).get(str(club["id"])) == player["id"],
                                         net=punting.get("net"), expected=punting.get("expectedNet")))
    data = {"year": game["year"], "cap": market["cap"], "positions": {}}
    for position, players in groups.items():
        if not players:
            continue
        players.sort(key=lambda row: row["annual"], reverse=True)
        top = (4100 if position == "P" else 7000) * market["cap"] / 301200
        data["positions"][position] = dict(qualifiers=len(players), topFiveAnnual=mean(p["annual"] for p in players[:5]),
                                          medianAnnual=median(p["annual"] for p in players),
                                          ordinaryAbove2026Top=sum(p["annual"] > top and not p["tagged"] for p in players),
                                          players=players)
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("save", type=Path)
    args = parser.parse_args()
    print(json.dumps(report(args.save), ensure_ascii=False, indent=2))
