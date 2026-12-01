"""Compare possessions with a scrimmage snap inside the 20 using nflverse schedules and play-by-play."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("schedule", type=Path)
parser.add_argument("play_by_play_folder", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
clubs = defaultdict(Counter)
with args.schedule.open(encoding="utf-8-sig", newline="") as stream:
    for game in csv.DictReader(stream):
        season = int(game["season"])
        if season not in range(2021, 2026) or game["game_type"] != "REG" or not game["home_score"]:
            continue
        for side in ("home", "away"):
            club = clubs[season, game[side + "_team"]]
            club["games"] += 1
            club["points"] += int(game[side + "_score"])

entries = set()
scored = set()
for season in range(2021, 2026):
    path = args.play_by_play_folder / f"play_by_play_{season}.csv.gz"
    with gzip.open(path, "rt", encoding="utf-8", newline="") as stream:
        for play in csv.DictReader(stream):
            if play["season_type"] != "REG" or not play["posteam"] or play["down"] in ("", "NA"):
                continue
            key = season, play["posteam"]
            club = clubs[key]
            if play["play_type"] == "punt":
                club["punts"] += 1
            if play["play_type"] not in ("pass", "run", "qb_kneel", "qb_spike"):
                continue
            drive = play["game_id"], play["drive"], key
            if play["yardline_100"] not in ("", "NA") and float(play["yardline_100"]) <= 20:
                entries.add(drive)
            if drive in entries and play["touchdown"] == "1" and play["td_team"] == play["posteam"]:
                scored.add(drive)
            gain = int(float(play["yards_gained"])) if play["yards_gained"] not in ("", "NA") else 0
            club["gains20"] += gain >= 20
            club["gains40"] += gain >= 40
            if play["down"] in ("1", "2"):
                club["earlySnaps"] += 1
                club["earlyYards"] += gain
            if play["down"] == "3":
                club["thirds"] += 1
                club["thirdDistance"] += int(play["ydstogo"])
                club["thirdFirsts"] += int(play["third_down_converted"] or "0")
for _, _, key in entries:
    clubs[key]["entered20"] += 1
for _, _, key in scored:
    clubs[key]["touchdownsWithRedZoneSnap"] += 1
rows = [{"year": year, "team": team, **values} for (year, team), values in sorted(clubs.items())]
args.output.write_text(json.dumps(rows, indent=2), encoding="utf-8")
