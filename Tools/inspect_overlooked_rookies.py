"""Read copies of real saved career checkpoints and the actual roster or rival-club card."""

import argparse
import json
from pathlib import Path
import shutil
import tempfile

from replay_tight_end_careers import read_career, session


def locate(state, key):
    for club in state["clubs"]:
        for athlete in club["players"]:
            if str(athlete["id"]) == key:
                return (
                    athlete,
                    club["name"],
                    (
                        "Roster"
                        if club["id"] == state["userClub"]
                        else f"Club/{club['id']}"
                    ),
                )
    market = state.get("market", {})
    for athlete in market.get("freeAgents", []):
        if str(athlete["id"]) == key:
            return athlete, "Free agent", "Free agents"
    for status in ("practice", "injured"):
        for club, players in market.get("reserves", {}).get(status, {}).items():
            for athlete in players:
                if str(athlete["id"]) == key:
                    return (
                        athlete,
                        state["clubs"][int(club)]["name"] + " " + status,
                        "Reserves" if int(club) == state["userClub"] else None,
                    )
    return None, "Unattached or retired", None


def checkpoint(engine, saved, cohort, probe):
    state = read_career(saved, include_history=False)
    key = state["id"]
    result = {}
    with tempfile.TemporaryDirectory(dir=saved.parent) as tmp:
        folder = Path(tmp)
        shutil.copyfile(saved, folder / (key + ".career"))
        with session(engine, folder, key) as send:
            rooms = {}
            for player, college in cohort.items():
                athlete, employer, room = locate(state, player)
                if room and room not in rooms and probe:
                    rooms[room] = send("view", screen=room)["rows"]
                row = next((r for r in rooms.get(room, []) if r["key"] == player), {})
                line = state["statistics"].get(player, {})
                result[player] = {
                    "name": college["report"]["name"],
                    "club": employer,
                    "surface": room,
                    "athleteSkillsForOfflineCheck": athlete["skills"]
                    if athlete
                    else None,
                    "line": {
                        k: line.get(k, 0)
                        for k in (
                            "snaps",
                            "specialSnaps",
                            "targets",
                            "catches",
                            "receivingYards",
                        )
                    },
                    "targetDepth": line.get("film", {}).get("receivingDepth"),
                    "draftOverview": row.get("reports", {}).get("draftOverview"),
                    "development": row.get("reports", {}).get("development"),
                }
    return result


def run(engine, case, arm):
    players = json.loads((case / "class.json").read_text(encoding="utf8"))["drafted"]
    results = {"opening": checkpoint(engine, case / "opening.career", players, False)}
    for season in range(1, 4):
        path = case / arm / f"season-{season}.career"
        results[str(season)] = checkpoint(engine, path, players, True)
    (case / arm / "cards-and-attributes.json").write_text(
        json.dumps(results, ensure_ascii=False, indent=2), encoding="utf8"
    )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("case", type=Path)
    cli.add_argument("arm")
    args = cli.parse_args()
    run(args.engine.resolve(), args.case.resolve(), args.arm)
