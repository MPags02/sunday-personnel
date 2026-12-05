import collections
import csv
import gzip
import hashlib
import io
import json
import urllib.request

ROOT = "https://github.com/nflverse/nflverse-data/releases/download/pbp"

def band(air):
    for last, name in ((-1, "behind line"), (4, "0-4"), (9, "5-9"), (14, "10-14"),
                       (19, "15-19"), (29, "20-29")):
        if air <= last:
            return name
    return "30+"

def count(counts, yards, touchdown, end_zone):
    counts["catches"] += 1
    counts["yardsAfterCatch"] += yards
    counts["noAdvance"] += yards <= 0
    counts["atLeastFive"] += yards >= 5
    counts["atLeastTen"] += yards >= 10
    counts["atLeastTwenty"] += yards >= 20
    counts["scoring"] += touchdown
    counts["scoredOnAirYards"] += end_zone and touchdown

def measure(year):
    url = f"{ROOT}/play_by_play_{year}.csv.gz"
    with urllib.request.urlopen(url, timeout=35) as response:
        source = response.read()
    seasons = collections.defaultdict(collections.Counter)
    skipped = 0
    with gzip.GzipFile(fileobj=io.BytesIO(source)) as raw:
        for play in csv.DictReader(io.TextIOWrapper(raw, encoding="utf-8")):
            if play["season_type"] != "REG" or play["play_type"] != "pass" or play["complete_pass"] != "1" or play["two_point_attempt"] == "1":
                continue
            try:
                air, yards, goal = (int(float(play[field])) for field in ("air_yards", "yards_after_catch", "yardline_100"))
            except ValueError:
                skipped += 1
                continue
            name = band(air)
            touchdown = play["pass_touchdown"] == "1"
            end_zone = air >= goal
            count(seasons[name], yards, touchdown, end_zone)
            if goal - air >= 10:
                count(seasons[f"{name} | room 10+"], yards, touchdown, end_zone)
    return {"sha256": hashlib.sha256(source).hexdigest(), "skipped": skipped, "catches": seasons}

print(json.dumps({year: measure(year) for year in range(2021, 2025)}, sort_keys=True))
