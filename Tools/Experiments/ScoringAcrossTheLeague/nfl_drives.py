"""Chart complete NFL regular seasons with the scoring observer's drive measures."""

import argparse
from collections import Counter, defaultdict
import csv
from dataclasses import dataclass
import gzip
import hashlib
import json
from pathlib import Path


SEASONS = range(2022, 2026)
SCRIMMAGE = {"pass", "run", "qb_kneel", "qb_spike"}
SOURCE = "https://github.com/nflverse/nflverse-data/releases/tag/pbp"


@dataclass
class Drive:
    yards_to_goal_at_start: int
    red_zone_snap: bool = False
    offensive_touchdown: bool = False
    punt: bool = False


def third_down_band(distance):
    if distance <= 1:
        return "1 or less"
    if distance <= 3:
        return "2-3"
    if distance <= 6:
        return "4-6"
    if distance <= 10:
        return "7-10"
    return "11+"


def summarize_season(path, standings):
    scores = {}
    drives = {}
    third = defaultdict(Counter)
    snaps = Counter()
    with gzip.open(path, "rt", newline="", encoding="utf-8") as source:
        for play in csv.DictReader(source):
            if play["season_type"] != "REG":
                continue
            game = play["game_id"]
            if play["total_home_score"] and play["total_away_score"]:
                scores[game] = int(play["total_home_score"]) + int(play["total_away_score"])

            club = play["posteam"]
            drive_id = play["fixed_drive"]
            spot = play["yardline_100"]
            if not (club and drive_id and spot):
                continue
            kind = play["play_type"]
            scrimmage = kind in SCRIMMAGE
            penalty = kind == "no_play" and play["penalty"] == "1"
            if play["two_point_attempt"] == "1" or not (scrimmage or penalty or kind in {"punt", "field_goal"}):
                continue

            key = game, drive_id, club
            yards_to_goal = int(float(spot))
            if key not in drives:
                drives[key] = Drive(yards_to_goal)
            drive = drives[key]
            if kind == "punt":
                drive.punt = True
            if not scrimmage:
                continue

            touchdown = play["touchdown"] == "1" and play["td_team"] == club
            drive.red_zone_snap |= yards_to_goal <= 20
            drive.offensive_touchdown |= touchdown
            snaps["passingTouchdowns"] += touchdown and play["pass_touchdown"] == "1"
            snaps["rushingTouchdowns"] += touchdown and play["rush_touchdown"] == "1"
            if play["down"] in {"1", "2"}:
                snaps["earlyDownSnaps"] += 1
                snaps["earlyDownYards"] += int(float(play["yards_gained"] or "0"))
            elif play["down"] == "3" and play["ydstogo"]:
                result = third[third_down_band(int(float(play["ydstogo"])))]
                result["attempts"] += 1
                result["converted"] += touchdown or (play["first_down"] == "1" and play["first_down_penalty"] != "1")

    team_games = 2 * len(scores)
    points = sum(scores.values())
    if (team_games, points) != (standings["teamGames"], standings["points"]):
        raise ValueError(f"{path.name}: game and point counts disagree with the NFL standings ({team_games}, {points})")
    teams_with_drives = {(game, club) for game, _, club in drives}
    if len(teams_with_drives) != team_games or {game for game, _ in teams_with_drives} != scores.keys():
        raise ValueError(f"{path.name}: charted drives do not cover both clubs in every game")

    with path.open("rb") as source:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
    return {
        "sourceSHA256": digest,
        "teamGames": team_games,
        "points": points,
        "possessions": len(drives),
        "possessionsStartingAtOwn20OrDeeper": sum(d.yards_to_goal_at_start >= 80 for d in drives.values()),
        "redZonePossessions": sum(d.red_zone_snap for d in drives.values()),
        "touchdowns": sum(d.offensive_touchdown for d in drives.values()),
        "redZoneTouchdowns": sum(d.red_zone_snap and d.offensive_touchdown for d in drives.values()),
        "punts": sum(d.punt for d in drives.values()),
        "third": third,
        **snaps,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", type=Path, help="directory with play_by_play_YEAR.csv.gz")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    official = json.loads(Path(__file__).with_name("nfl-regular-seasons.json").read_text())
    standings = {row["year"]: row for row in official["standings"]}
    seasons = {
        str(year): summarize_season(args.inputs / f"play_by_play_{year}.csv.gz", standings[year])
        for year in SEASONS
    }
    comparison = (
        (seasons["2024"]["passingTouchdowns"], official["passing"]["counts"]["passTD"]),
        (seasons["2024"]["rushingTouchdowns"], official["rushing"]["counts"]["rushTD"]),
    )
    if any(charted != official_total for charted, official_total in comparison):
        raise ValueError(f"2024 passing and rushing touchdowns disagree with the NFL totals {comparison}")
    args.output.write_text(json.dumps({"source": SOURCE, "seasons": seasons}, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
