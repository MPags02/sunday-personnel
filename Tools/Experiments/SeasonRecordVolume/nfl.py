import collections
import csv
import gzip
import json
import pathlib
import sys

PLAYER_FIELDS = {
    "attempts": "attempts", "completions": "completions", "passingYards": "passing_yards",
    "targets": "targets", "receptions": "receptions", "receivingYards": "receiving_yards",
    "fieldGoalAttempts": "fg_att", "fieldGoals": "fg_made",
}

def integer(row, key):
    value = row.get(key, "")
    return 0 if value in ("", "NA") else int(float(value))

def load_csv(path):
    with gzip.open(path, "rt", newline="") as handle:
        yield from csv.DictReader(handle)

def season(year, path):
    players = collections.defaultdict(collections.Counter)
    for play in load_csv(path):
        player = play["player_id"]
        if not player:
            continue
        line = players[player]
        for field, key in PLAYER_FIELDS.items():
            line[field] += integer(play, key)
    leaders = {}
    for field in ("passingYards", "receptions", "receivingYards", "fieldGoals"):
        best = max(players, key=lambda player: (players[player][field], player))
        leaders[field] = players[best]
    totals = {field: sum(line[field] for line in players.values()) for field in PLAYER_FIELDS}
    return {"year": year, "leaders": leaders, "league": totals}

def kick_choices(paths):
    totals = collections.defaultdict(collections.Counter)
    for path in paths:
        for play in load_csv(path):
            if play["season_type"] != "REG" or play["play_type"] == "no_play" or play["yardline_100"] in ("", "NA"):
                continue
            down = integer(play, "down")
            kick = play["play_type"] == "field_goal"
            if not kick and (down != 4 or play["play_type"] in ("kickoff", "extra_point")):
                continue
            distance = integer(play, "kick_distance") if kick else integer(play, "yardline_100") + 17
            if not distance:
                continue
            band = "under 30" if distance < 30 else "70+" if distance >= 70 else f"{distance // 10 * 10}–{distance // 10 * 10 + 9}"
            count = totals[band]
            count["opportunities"] += down == 4
            count["attempts"] += kick
            count["makes"] += kick and play["field_goal_result"] == "made"
    return totals

if __name__ == "__main__":
    folder = pathlib.Path(sys.argv[1])
    for year in range(2000, 2026):
        print(json.dumps(season(year, folder / f"players-{year}.csv.gz"), sort_keys=True))
    print(json.dumps({"kickDistances2021to2025": kick_choices(sorted(folder.glob("pbp-*.csv.gz")))}, sort_keys=True))
