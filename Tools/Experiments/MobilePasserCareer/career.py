"""Follow conference, personnel, health and actual QB assignments in a signed Windows career."""

import argparse
from collections import Counter
import json
from pathlib import Path
import runpy
import shutil
import sys

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "Tools"))
from audit_simulation import advance_offseason, read_career

engine = runpy.run_path(str(root / "Windows/test-spring-bid-order.py"))["engine"]


def find_player(state, pid):
    for team in state["clubs"]:
        for person in team["players"]:
            if person["id"] == pid:
                return team, person
    for person in state["market"]["freeAgents"]:
        if person["id"] == pid:
            return None, person
    return None, None


def opening(executable, directory, seed):
    directory.mkdir(parents=True)
    with engine(executable, directory) as send:
        jobs = send("new", seed=seed)
        key = jobs["careerID"]
        file = directory / (key + ".career")
        state = read_career(file, include_history=False)
        choices = []
        for offer in jobs["rows"]:
            team = state["clubs"][int(offer["key"])]
            for rank, person in enumerate(p for p in team["players"] if p["position"] == "QB"):
                choices.append({"club": team["id"], "team": team["name"], "rank": rank + 1,
                                **{k: person[k] for k in ("id", "name", "age", "style", "skills")}})
        (directory / "offers.json").write_text(json.dumps(choices, indent=2))
        return choices


def run(executable, directory, club, pid, years):
    file = next(directory.glob("*.career"))
    seasons = []
    with engine(executable, directory) as send:
        send("load", key=file.stem)
        send("job", key=str(club))
        for _ in range(years):
            start = read_career(file, include_history=False)
            year = start["year"]
            team, player = find_player(start, pid)
            if team and team["id"] == start.get("userClub"):
                roster = send("view", screen="Roster")
                row = next(r for r in roster["rows"] if r["key"] == str(pid))
                while any(action["code"] == "raise" for action in row.get("actions", [])):
                    roster = send("raise", screen="Roster", key=str(pid))
                    row = next(r for r in roster["rows"] if r["key"] == str(pid))
            shutil.copyfile(file, directory / f"{year}-opening.checkpoint")
            seen = set()
            film = []
            for week in range(1, 19):
                send("week")
                live = read_career(file, include_history=False)
                game = live.get("latestGame") or {}
                fixture = (game.get("playedFixture") or {}).get("scheduled", {})
                if fixture.get("week") != week or fixture["fixture"] in seen:
                    continue
                seen.add(fixture["fixture"])
                for play in game["events"]:
                    pass_evidence = play.get("pass", {})
                    if play["kind"] in ("scramble", "sack") or play.get("readOption", {}).get("kept"):
                        film.append({"week": week, "fixture": fixture["fixture"], "play": play["id"],
                                     "passer": play.get("passerID", play.get("carrierID")),
                                     "kind": play["kind"], "yards": play["yards"], "toGo": play["toGo"],
                                     "down": play["down"], "spot": play["spot"], "quarter": play["quarter"],
                                     "seconds": play["seconds"], "points": play["points"],
                                     "slide": play.get("readOption", {}).get("slid") or pass_evidence.get("scrambleSlide"),
                                     "tackle": play.get("tackle", {}).get("playerID"), "out": play.get("ranOutOfBounds"),
                                     "pressure": pass_evidence.get("pressured"), "lane": pass_evidence.get("scrambleLane"),
                                     "deepFirst": pass_evidence.get("lookedDeep")})
            send("seasonEnd")
            send("load", key=file.stem)
            closed = read_career(file, include_history=False)
            rec = closed["statistics"].get(str(pid), {})
            results = {"year": year, "gmClub": start.get("userClub"), "club": team and team["id"],
                       "team": team and team["name"], "plan": team and team["plan"], "passer": player,
                       "season": rec, "games": len(seen), "film": film}
            seasons.append(results)
            (directory / "seasons.json").write_text(json.dumps(seasons, indent=2))
            print(year, player and (player["name"], player["age"], round(player["skills"]["speed"], 2)),
                  rec.get("attempts"), rec.get("sacksTaken"), Counter(p["kind"] for p in film), flush=True)
            if len(seasons) != years:
                advance_offseason(send, file.stem, year)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--seed", type=int)
    parser.add_argument("--club", type=int)
    parser.add_argument("--quarterback", type=int)
    parser.add_argument("--years", default=4, type=int)
    options = parser.parse_args()
    if options.seed is not None:
        print([(p["team"], p["id"], p["name"], p["rank"], p["age"], round(p["skills"]["speed"])) for p in opening(options.engine, options.directory, options.seed)])
    else:
        run(options.engine, options.directory, options.club, options.quarterback, options.years)
