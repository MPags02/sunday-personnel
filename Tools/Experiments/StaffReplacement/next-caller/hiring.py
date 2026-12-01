"""Replay the actual rival hiring order from an isolated copy of an end-of-season career.
Use --club more than once to follow clubs competing for the same applicant.
With --follow, reopen after hiring, complete ordinary free agency and the draft, and play the next season.
"""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import tempfile


game = runpy.run_path(str(Path(__file__).resolve().parents[4] / "Windows/test-offer-comparison.py"))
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
        if player["id"] not in still_here or player["position"] not in ("QB", "RB", "WR", "TE", "EDGE", "CB"):
            continue
        metrics = {"QB": ["attempts", "passYards", "sacksTaken"], "RB": ["rushes", "rushYards", "receivingYards"],
                   "WR": ["targets", "catches", "receivingYards"], "TE": ["targets", "catches", "receivingYards"],
                   "EDGE": ["snaps", "pressures", "defensiveSacks"], "CB": ["snaps", "passBreakups", "interceptionsMade"]}[player["position"]]
        def totals(state):
            team_lines = state.get("teamStatistics")
            if team_lines is None:
                return [None for key in metrics]
            line = team_lines.get(str(club), {}).get(str(player["id"]), {})
            return [line.get(key, 0) for key in metrics]
        rows.append(dict(player=player["name"], position=player["position"], metrics=metrics,
                         before=totals(before), following=totals(following)))
    # Show the returning player at each position with the most work in the finishing season.
    return [max((row for row in rows if row["position"] == position), key=lambda row: row["before"][0] or 0)
            for position in ("QB", "RB", "WR", "TE", "EDGE", "CB") if any(row["position"] == position for row in rows)]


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
    staff = before["staffOffice"]
    occupied = {p["id"]: dict(p) for team in staff["staffs"] for p in team}
    available = {p["id"]: dict(p) for p in staff["candidates"]}
    staff_by_role = [{p["role"]: p for p in team} for team in staff["staffs"]]
    jobs = list(staff.get("appointments", []))
    report["openings"] = []
    for index, job in enumerate(new_jobs):
        role, dest = job["role"], job["club"]
        prior = staff_by_role[dest][role]
        incoming = available.pop(job["person"], None) or occupied[job["person"]]
        if role == HEAD:
            available[prior["id"]] = prior
        elif index > 0 and new_jobs[index-1].get("previousClub") == dest and role in (OFFENSE, DEFENSE):
            def eligible(person):
                if person["role"] == role:
                    return True
                if person["role"] != HEAD:
                    return False
                service = person.get("coordinatorService", {}).get(str(dest))
                if service:
                    return service == role
                if any(r["club"] == dest and r["games"] > 0 for r in person.get("defensiveCallRecords", [])):
                    return role == DEFENSE
                history = [j for j in jobs if j["person"] == person["id"]]
                for earlier, later in reversed(list(zip(history, history[1:]))):
                    if earlier["club"] == dest and earlier["role"] in (OFFENSE, DEFENSE, "Special teams") and not earlier.get("acting") and later["year"] > earlier["year"]:
                        return earlier["role"] == role
                return False
            key = "attack" if role == OFFENSE else "defense"
            prefix = "offense/" if role == OFFENSE else "defense/"
            film = {}
            for p in before["clubs"][dest]["players"] + before["market"].get("reserves", {}).get("injured", {}).get(str(dest), []) + before["market"].get("reserves", {}).get("practice", {}).get(str(dest), []):
                pid = str(p["id"])
                if len(before["market"]["contracts"].get(pid, {}).get("salaries", [])) <= 1 and pid not in before["market"].get("extensions", {}):
                    continue
                for scheme, count in before["statistics"].get(pid, {}).get("schemeSnaps", {}).items():
                    if scheme.startswith(prefix):
                        film[scheme[len(prefix):]] = film.get(scheme[len(prefix):], 0) + count
            funds = staff["budgets"][dest] - sum(salary(p) for p in staff_by_role[dest].values()) + salary(prior)
            candidates = [incoming] + [p for p in available.values() if eligible(p)]
            choices = [dict(name=p["name"], id=p["id"], offered=salaried, affordable=salaried <= funds, former_head=p["role"] == HEAD,
                            total_staff_games=p["games"], teaching=p["teaching"], adaptation=p["adaptation"], scheme=p[key],
                            returning_signed_player_snaps=film.get(p[key],0))
                       for p in candidates for salaried in [salary(dict(p,role=role))]]
            report["openings"].append(dict(club=dest, role=role, incumbent=prior["name"], chosen=job["name"],
                calls_plays=role == DEFENSE or not staff_by_role[dest][HEAD]["callsOffense"], gm=before.get("userClub") == dest,
                budget_for_job=funds, owner_budget=staff["budgets"][dest], options=sorted(choices,key=lambda j:(j["offered"],j["id"]))))
        staff_by_role[dest][role] = dict(incoming,role=role)
        jobs.append(job)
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
