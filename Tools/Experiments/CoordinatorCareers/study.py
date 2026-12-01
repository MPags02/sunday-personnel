"""Trace coordinator tenure and export a funded, opposing punt preference from a saved career."""
import argparse
from collections import Counter
from pathlib import Path
import plistlib
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from audit_simulation import read_career


def salary(member):
    base = {"Head coach": 3500, "Offensive coordinator": 1300,
            "Defensive coordinator": 1300}.get(member["role"], 550)
    return base + int((member["teaching"] + member["adaptation"] + member["evaluation"] - 150) * base / 150)


def season_punts(career):
    totals = {}
    for history in career.get("playerHistory", {}).values():
        for season in history:
            group = season.get("club")
            stats = season["line"].get("punting")
            if group is not None and stats and "expectedNet" in stats:
                totals.setdefault((season["year"], group), Counter()).update(stats)
    for club, players in career.get("teamStatistics", {}).items():
        current = Counter()
        for player in players.values():
            stats = player.get("punting")
            if stats and "expectedNet" in stats:
                current.update(stats)
        if current:
            totals[career["year"], int(club)] = current
    return totals


def annual_rank(totals, club):
    for year in sorted({year for year, who in totals}):
        league = []
        for (recorded_year, identifier), line in totals.items():
            if recorded_year == year and line["punts"] >= 35:
                difference = (line["net"] - line["expectedNet"]) / line["punts"]
                league.append((difference, identifier))
        for rank, (net, identifier) in enumerate(sorted(league), start=1):
            if identifier == club:
                yield year, round(net, 2), rank, len(league)


def run(file, club, export):
    career = read_career(file)
    office = career["staffOffice"]
    moves = office.get("appointments", [])
    print("Recorded moves", dict(Counter(m["role"] for m in moves)))
    if career["history"] and min(s["year"] for s in career["history"]) == 2026:
        roles = ["Head coach", "Offensive coordinator", "Defensive coordinator", "Special teams",
                 "Player development", "Scouting director", "Medical director"]
        # IDs 1 through 224 were assigned in club and role order in these 2026 founding classes.
        original = Counter()
        for team, staff in enumerate(office["staffs"]):
            for member in staff:
                if member["id"] == team * len(roles) + roles.index(member["role"]) + 1:
                    original[member["role"]] += 1
        print("Founding employees still in their original jobs", dict(original))
    if club is None:
        return
    staff = office["staffs"][club]
    coach = next(m for m in staff if m["role"] == "Special teams")
    budget = office["budgets"][club]
    payroll = sum(map(salary, staff))
    print(career["clubs"][club]["name"], coach["name"], "salary/payroll/budget in $000", salary(coach), payroll, budget)
    print("Net minus expected per punt and rank from lowest (clubs with 35+ punts):", list(annual_rank(season_punts(career), club)))
    alternatives = [candidate for candidate in office["candidates"] if candidate["role"] == "Special teams"
                    and candidate["directionalPunts"] != coach["directionalPunts"]
                    and payroll - salary(coach) + salary(candidate) <= budget]
    print("Funded alternative styles", [(m["name"], salary(m)) for m in alternatives])
    if export:
        if not alternatives:
            raise SystemExit("There is no funded alternative with the other punt preference")
        opponents = []
        for fixture in career["schedule"]:
            if fixture["week"] <= 18 and club in (fixture["home"], fixture["away"]):
                opponent = fixture["away"] if fixture["home"] == club else fixture["home"]
                opponents.append(career["clubs"][opponent])
        with export.open("xb") as output:
            plistlib.dump(dict(crew=career["clubs"][club], opponents=opponents,
                               current=coach, available=alternatives[0]), output, fmt=plistlib.FMT_BINARY)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path)
    parser.add_argument("--club", type=int)
    parser.add_argument("--export", type=Path)
    args = parser.parse_args()
    if args.export and args.club is None:
        parser.error("--export requires --club")
    run(args.file, args.club, args.export)
