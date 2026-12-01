"""Trace a real Windows hiring market, then follow the same players through the next season.

python -B Tools/Experiments/CoordinatorCareers/replay_rival_hiring.py --engine path/to/PersonnelEngine.exe --seed 73153 --club 8 --club 24 --follow
Optionally use --opening to replay a saved, completed season immediately before retention.
"""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import tempfile


game = runpy.run_path(str(Path(__file__).resolve().parents[3] / "Windows/test-offer-comparison.py"))
engine, read = game["engine"], game["read_career"]
HEAD, OFFENSE, DEFENSE = "Head coach", "Offensive coordinator", "Defensive coordinator"


def salary(person):
    base = {HEAD: 3500, OFFENSE: 1300, DEFENSE: 1300}.get(person["role"], 550)
    score = sum(person[key] for key in ("teaching", "adaptation", "evaluation")) - 150
    return base + int(score * base / 150)


def club_card(career, club):
    office = career["staffOffice"]
    staff = {person["role"]: person for person in office["staffs"][club]}
    caller = staff[HEAD] if staff[HEAD]["callsOffense"] else staff[OFFENSE]
    plan = career["clubs"][club]["plan"]
    standing = next(row for row in career["history"][-1]["standings"] if row["id"] == club)
    owner = career["offices"][club]
    return dict(club=career["clubs"][club]["name"], staff={role: staff[role]["name"] for role in (HEAD, OFFENSE, DEFENSE)},
                caller=caller["name"], offense=plan["offense"], defense=plan["defense"],
                familiarity=[plan["offensiveFamiliarity"], plan["defensiveFamiliarity"]],
                staff_pay_thousands=sum(map(salary, staff.values())), staff_budget_thousands=office["budgets"][club],
                completed_season={k: standing[k] for k in ("wins", "losses", "ties", "pointsFor", "pointsAgainst")},
                owner_target=owner["targetWins"], owner_patience=owner["patience"])


def returning_production(before, following, club):
    rows = []
    still_here = {p["id"] for p in following["clubs"][club]["players"]}
    for player in before["clubs"][club]["players"]:
        if player["id"] not in still_here or player["position"] not in ("QB", "RB", "WR", "TE"):
            continue
        metrics = {"QB": ["attempts", "passYards", "sacksTaken"], "RB": ["rushes", "rushYards", "receivingYards"],
                   "WR": ["targets", "catches", "receivingYards"], "TE": ["targets", "catches", "receivingYards"]}[player["position"]]
        def totals(state):
            line = state["statistics"].get(str(player["id"]), {})
            return [line.get(key, 0) for key in metrics]
        rows.append(dict(player=player["name"], position=player["position"], metrics=metrics,
                         before=totals(before), following=totals(following)))
    # Show the returning player at each position with the most work in the finishing season.
    return [max((row for row in rows if row["position"] == position), key=lambda row: row["before"][0])
            for position in ("QB", "RB", "WR", "TE") if any(row["position"] == position for row in rows)]


def replay(args, saves):
    if args.opening:
        career = saves / args.opening.name
        shutil.copyfile(args.opening, career)
    else:
        with engine(args.source_engine or args.engine, saves) as send:
            page = send("new", seed=args.seed)
            career = saves / (page["careerID"] + ".career")
            send("job", key=page["rows"][0]["key"])
            send("seasonEnd")
    before = read(career, include_history=False)
    with engine(args.engine, saves) as send:
        send("load", key=career.stem)
        page = send("retention")
    # All results below this line must survive a full process restart.
    spring = read(career, include_history=False)
    office = before["staffOffice"]
    new_jobs = spring["staffOffice"].get("appointments", [])[len(office.get("appointments", [])):]
    initial_people = {p["id"]: p for staff in [*office["staffs"], office["candidates"]] for p in staff}
    rows = []
    for job in new_jobs:
        source = job.get("previousClub")
        person = initial_people.get(job["person"], {})
        held = any(p["id"] == job["person"] for p in office["staffs"][source]) if source is not None else None
        rows.append(dict(coach=job["name"], job=job["role"], destination=before["clubs"][job["club"]]["name"],
                         source=before["clubs"][source]["name"] if source is not None else None,
                         held_at_season_end=held, prior_games=person.get("games"), prior_wins=person.get("wins")))
    clubs = args.club or sorted({job["club"] for job in new_jobs})
    report = dict(year=before["year"], appointments=rows, clubs={str(club): dict(before=club_card(before, club),
                  spring=club_card(spring, club)) for club in clubs})
    if args.follow:
        with engine(args.engine, saves) as send:
            page = send("load", key=career.stem)
            if not isinstance(spring.get("userClub"), int):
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
            send("seasonEnd")
        following = read(career, include_history=False)
        for club in clubs:
            report["clubs"][str(club)].update(following=club_card(following, club),
                                              returning_players=returning_production(before, following, club))
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--source-engine", type=Path)
    parser.add_argument("--opening", type=Path)
    parser.add_argument("--seed", type=int, default=73153)
    parser.add_argument("--club", type=int, action="append")
    parser.add_argument("--follow", action="store_true")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as root:
        print(json.dumps(replay(args, Path(root)), indent=2, ensure_ascii=False))
