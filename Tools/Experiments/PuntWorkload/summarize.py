"""Compare punt workloads across weak and strong offenses in complete career seasons."""

import argparse
from collections import Counter
import json
from pathlib import Path


def drive_totals(drives):
    totals = Counter()
    for drive in drives:
        backed_up = drive["start"] <= 20
        totals["possessions"] += 1
        totals["starting_yards"] += drive["start"]
        totals["starts_at_own_20_or_deeper"] += backed_up
        for field in ("snaps", "thirdDowns", "thirdYards", "thirdConversions", "sacks", "offensePenalties",
                      "defensePenalties", "fourthAttempts", "fourthConversions"):
            totals[field] += drive[field]
        if drive["end"] == "Punt":
            totals["punts"] += 1
            totals["punts_on_drives_starting_at_own_20_or_deeper"] += backed_up
            totals["punt_field_position"] += drive["puntSpot"]
            totals["punt_yards_to_go"] += drive["puntDistance"]
            totals["punt_drives_with_sack"] += drive["sacks"] > 0
            totals["punt_drives_with_offense_penalty"] += drive["offensePenalties"] > 0
        totals[f"ended_{drive['end'].lower().replace(' ', '_')}"] += 1
    return totals


def team_seasons(season):
    teams = [Counter() for _ in season["clubs"]]
    extremes = []
    for game in season["games"]:
        for side in ("home", "away"):
            club = game[side]
            teams[club]["games"] += 1
            teams[club]["points"] += game[f"{side}Points"]
            teams[club].update(drive_totals(drive for drive in game["drives"] if drive["club"] == club))
    for club, (name, numbers) in enumerate(zip(season["clubs"], teams)):
        if numbers["games"] != 17:
            raise ValueError(f"{name} did not complete 17 games in {season['year']}")
        extremes.append({"name": name, "club": club, "seed": season["seed"], "year": season["year"], "totals": numbers})
    if sum(team["punts"] for team in teams) != sum(row["seasonPunts"] for row in season["punters"]):
        raise ValueError("Team possession totals and archived punter totals disagree")
    return sorted(extremes, key=lambda team: (team["totals"]["points"], team["club"]))


def combine(teams):
    totals = Counter()
    for team in teams:
        totals.update(team["totals"])
    return {"team_seasons": len(teams), "totals": totals}


def summarize(seasons):
    low, high, all_teams, all_punters = [], [], [], []
    for season in seasons:
        teams = team_seasons(season)
        low += teams[:8]
        high += teams[-8:]
        all_teams += teams
        all_punters += [dict(row, seed=season["seed"], year=season["year"]) for row in season["punters"]]
    return {
        "league_seasons": len(seasons), "bottom_eight_by_points": combine(low), "top_eight_by_points": combine(high),
        "league": combine(all_teams), "highest_punt_clubs": sorted(all_teams, key=lambda row: -row["totals"]["punts"])[:8],
        "highest_punters": sorted(all_punters, key=lambda row: -row["seasonPunts"])[:8],
        "julian_burns": [row for row in all_punters if row.get("name") == "Julian Burns"],
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", nargs="+", type=Path)
    inputs = parser.parse_args()
    seasons = [json.loads(line) for path in inputs.runs for line in path.read_text().splitlines() if line.strip()]
    if not seasons or len({(row["seed"], row["year"]) for row in seasons}) != len(seasons):
        parser.error("Supply distinct complete career seasons.")
    print(json.dumps(summarize(seasons), indent=2))
