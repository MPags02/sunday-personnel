import collections
import csv
import gzip
import io
import json
import urllib.request

ROOT = "https://github.com/nflverse/nflverse-data/releases/download/pbp"
MISSING = {"", "NA", "NaN"}


def distance_band(yards, last_band):
    if yards == 1:
        return "1"
    if yards <= 5:
        return "2–5"
    if yards <= 10:
        return "6–10"
    return last_band


def measure(year):
    cells = collections.defaultdict(lambda: collections.defaultdict(lambda: collections.defaultdict(collections.Counter)))
    games = set()
    near_goal = collections.defaultdict(collections.Counter)
    url = f"{ROOT}/play_by_play_{year}.csv.gz"
    with urllib.request.urlopen(url, timeout=75) as body, gzip.GzipFile(fileobj=body) as data:
        for play in csv.DictReader(io.TextIOWrapper(data, encoding="utf-8")):
            if play["season_type"] != "REG":
                continue
            games.add(play["game_id"])
            if play["play_type"] not in {"pass", "run"} or play["two_point_attempt"] == "1":
                continue
            if any(play[k] in MISSING for k in ("posteam", "yardline_100", "down", "ydstogo")):
                continue
            if play["qb_kneel"] == "1" or play["qb_spike"] == "1":
                continue
            goal, down, to_go = (int(float(play[k])) for k in ("yardline_100", "down", "ydstogo"))
            if not (1 <= goal <= 20 and 1 <= down <= 4 and to_go > 0):
                continue
            dropback = play["qb_dropback"] == "1"
            designed = play["play_type"] == "run" and play["qb_scramble"] != "1" and not dropback
            if not (dropback or designed):
                continue
            cell = cells[distance_band(goal, "11–20")][down][distance_band(to_go, "11+")]
            cell["snaps"] += 1
            cell["designedRuns"] += designed
            touchdown = designed and play["rush_touchdown"] == "1" and play["td_team"] == play["posteam"]
            cell["rushingTouchdowns"] += touchdown
            if down == 1 and 6 <= goal <= 10:
                first_down = near_goal[f"{goal} · {to_go}"]
                first_down["snaps"] += 1
                first_down["designedRuns"] += designed
                first_down["rushingTouchdowns"] += touchdown
                if designed:
                    yards = play["yards_gained"]
                    if yards in MISSING:
                        first_down["missingRushYards"] += 1
                    else:
                        first_down[f"yards:{int(float(yards))}"] += 1
    assert len(games) == (271 if year == 2022 else 272), (year, len(games))
    return {"games": len(games), "source": url, "opportunities": cells, "nearGoalFirstDown": near_goal}


print(json.dumps({year: measure(year) for year in range(2021, 2025)}, sort_keys=True))
