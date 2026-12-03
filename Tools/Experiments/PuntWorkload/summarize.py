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

    def rate(numerator, denominator):
        return round(totals[numerator] / totals[denominator], 4) if totals[denominator] else None

    return {"team_seasons": len(teams), "totals": totals, "rates": {
        "punts_per_team_game": rate("punts", "games"),
        "punt_share_of_possessions": rate("punts", "possessions"),
        "offensive_touchdowns_per_possession": rate("ended_touchdown", "possessions"),
        "mean_start_yards_from_own_goal": rate("starting_yards", "possessions"),
        "punt_rate_from_own_20_or_deeper": rate("punts_on_drives_starting_at_own_20_or_deeper",
                                                  "starts_at_own_20_or_deeper"),
        "mean_third_down_yards_to_go": rate("thirdYards", "thirdDowns"),
        "third_down_conversion_share": rate("thirdConversions", "thirdDowns"),
        "fourth_down_attempts_per_team_game": rate("fourthAttempts", "games"),
        "fourth_down_conversion_share": rate("fourthConversions", "fourthAttempts"),
        "mean_yards_to_go_when_punting": rate("punt_yards_to_go", "punts"),
        "mean_punt_spot_yards_from_own_goal": rate("punt_field_position", "punts"),
        "sacks_per_team_game": rate("sacks", "games"),
        "offensive_penalties_per_team_game": rate("offensePenalties", "games"),
        "share_of_punt_drives_with_a_sack": rate("punt_drives_with_sack", "punts"),
        "share_of_punt_drives_with_an_offense_penalty": rate("punt_drives_with_offense_penalty", "punts"),
    }}


def punter_trajectories(seasons, leaders):
    tracked = {(row["seed"], row["player"]) for row in leaders}
    trajectories = []
    for season in seasons:
        for row in season["punters"]:
            if (season["seed"], row["player"]) not in tracked:
                continue
            key = str(row["player"])
            games = [{"week": game["week"], "punts": game["punts"][key]} for game in season["games"] if key in game["punts"]]
            if sum(game["punts"] for game in games) != row["seasonPunts"]:
                raise ValueError(f"Game punts did not reconcile for {row['name']} in {season['year']}")
            trajectories.append(dict(row, seed=season["seed"], year=season["year"], game_punts=games))
    return trajectories


def summarize(seasons):
    low, high, low_offense, high_offense, all_teams, all_punters = [], [], [], [], [], []

    def touchdown_rate_key(team):
        totals = team["totals"]
        return totals["ended_touchdown"] / totals["possessions"], team["club"]

    for season in seasons:
        teams = team_seasons(season)
        low += teams[:8]
        high += teams[-8:]
        by_offense = sorted(teams, key=touchdown_rate_key)
        low_offense += by_offense[:8]
        high_offense += by_offense[-8:]
        all_teams += teams
        all_punters += [dict(row, seed=season["seed"], year=season["year"]) for row in season["punters"]]
    leaders = sorted(all_punters, key=lambda row: -row["seasonPunts"])[:8]
    return {
        "league_seasons": len(seasons), "bottom_eight_by_points": combine(low), "top_eight_by_points": combine(high),
        "bottom_eight_by_offensive_touchdown_rate": combine(low_offense),
        "top_eight_by_offensive_touchdown_rate": combine(high_offense),
        "league": combine(all_teams), "highest_punt_clubs": sorted(all_teams, key=lambda row: -row["totals"]["punts"])[:8],
        "highest_punters": leaders,
        "punter_trajectories": punter_trajectories(seasons, leaders[:4]),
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
