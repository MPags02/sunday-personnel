"""Build prior-club checks from a historical season's original home and away game rosters."""

import argparse
import json
from pathlib import Path
import plistlib
from season import read_career

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("save", type=Path)
p.add_argument("output", type=Path)
args = p.parse_args()
state = read_career(args.save)
year = state["year"]
assert state["market"]["phase"] == "Free agency" and "lastRosterSeason" not in state["market"]
games = plistlib.loads(state["leagueGameSeasons"][str(year)]["data"])
teams = {}
for game in games:
    for side in ("home", "away"):
        for player in game[side + "Players"]:
            teams.setdefault(player, set()).add(game[side])
checks = []
for player in state["market"]["freeAgents"]:
    pid = player["id"]
    for club in sorted(teams.get(pid, set())):
        checks.append(dict(kind="archived game", club=club, player=pid, name=player["name"], expected=True))
    season = next((r for r in state.get("playerHistory", {}).get(str(pid), []) if r["year"] == year), None)
    if (
        not teams.get(pid)
        and season
        and season.get("development", {}).get("practiceSquad")
        and season["line"]["snaps"] == 0
    ):
        checks.append(
            dict(
                kind="practice-only file",
                club=season["club"],
                player=pid,
                name=player["name"],
                expected=False,
            )
        )
args.output.write_text(json.dumps({"year": year, "examples": checks}, indent=2), encoding="utf8")
