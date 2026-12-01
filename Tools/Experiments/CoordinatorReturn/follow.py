"""Compare retaining the current coordinator with bringing a former one back, through Week 23."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import tempfile


support = runpy.run_path(str(Path(__file__).resolve().parents[3] / "Windows/test-offer-comparison.py"))
engine, read = support["engine"], support["read_career"]


def snapshot(state, club, role):
    staff = {person["role"]: person for person in state["staffOffice"]["staffs"][club]}
    plan = state["clubs"][club]["plan"]
    return dict(year=state["year"], week=state["week"], head=staff["Head coach"]["name"], coordinator=staff[role]["name"],
                games=staff[role]["games"], wins=staff[role]["wins"], team=state["clubs"][club]["name"],
                offense=plan["offense"], defense=plan["defense"], user=state.get("userClub"))


def play(executable, source, saves, candidate, role, hire):
    initial = read(source, include_history=False)
    saves.mkdir()
    career = saves / (initial["id"] + ".career")
    shutil.copyfile(source, career)
    club = initial["userClub"]
    with engine(executable, saves) as send:
        page = send("load", key=career.stem)
        if hire:
            page = send("hire", screen="Return to staff/" + str(candidate), key=str(candidate), option=role)
        if initial["market"]["phase"] == "Season review":
            page = send("retention")
        if not isinstance(read(career, include_history=False).get("userClub"), int):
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
        opening = read(career, include_history=False)
        send("seasonEnd")
    with engine(executable, saves) as send:
        send("load", key=career.stem)
    following = read(career, include_history=False)
    players = []
    next_roster = {p["id"] for p in opening["clubs"][club]["players"]}
    for position, metrics in [("QB", ["attempts", "passYards", "sacksTaken"]), ("WR", ["targets", "receivingYards"]),
                              ("CB", ["snaps", "passBreakups"]), ("EDGE", ["snaps", "pressures"])]:
        returning = [p for p in initial["clubs"][club]["players"] if p["id"] in next_roster and p["position"] == position]
        if not returning:
            continue
        def line(state, player):
            stats = state["teamStatistics"].get(str(club), {}).get(str(player["id"]), {})
            return [stats.get(key, 0) for key in metrics]
        player = max(returning, key=lambda person: line(initial, person)[0])
        players.append(dict(name=player["name"], position=position, metrics=metrics,
                            previous=line(initial, player), next=line(following, player)))
    ending = next(s for s in following["history"][-1]["standings"] if s["id"] == club)
    return dict(before=snapshot(initial, club, role), opening=snapshot(opening, club, role), end=snapshot(following, club, role),
                record={k: ending[k] for k in ("wins", "losses", "ties", "pointsFor", "pointsAgainst")}, players=players)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("career", type=Path)
    parser.add_argument("candidate", type=int)
    parser.add_argument("role")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as directory:
        for label in ("retain", "hire"):
            result = play(args.engine, args.career, Path(directory) / label, args.candidate, args.role, label == "hire")
            print(label, json.dumps(result, indent=2))
