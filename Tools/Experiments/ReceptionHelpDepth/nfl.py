"""Count box-score tackle help for completed regular-season passes by air depth."""
from collections import Counter, defaultdict
from urllib.request import urlopen
import csv
import gzip
import io
import json

URL = "https://github.com/nflverse/nflverse-data/releases/download/pbp/play_by_play_{}.csv.gz"
YEARS = range(2021, 2026)
TARGETS = ((0, 4), (5, 9), (10, 14), (15, 19), (20, 24), (25, 29), (30, 39))

def depth_band(air):
    if air < 0:
        return "behind line"
    return next((f"{lo}–{hi}" for lo, hi in TARGETS if lo <= air <= hi), "40+")

def yes(value):
    return value in ("1", "1.0")

def credit(row, name, count):
    return any(row[f"{name}_{index}_player_id"] and row[f"{name}_{index}_team"] == row["defteam"]
               for index in range(1, count + 1))

def count(counts, row):
    solo = credit(row, "solo_tackle", 2)
    shared = credit(row, "tackle_with_assist", 2)
    helper = credit(row, "assist_tackle", 4)
    counts["completions"] += 1
    counts["tackled"] += int(solo or shared or helper)
    counts["assisted"] += int(shared or helper)
    counts["wentOut"] += int(yes(row.get("out_of_bounds", "")))

result = {}
combined_bands, combined_yards = defaultdict(Counter), defaultdict(Counter)
for year in YEARS:
    bands, yards = defaultdict(Counter), defaultdict(Counter)
    games = set()
    with urlopen(URL.format(year), timeout=60) as source:
        for row in csv.DictReader(io.TextIOWrapper(gzip.GzipFile(fileobj=source), encoding="utf-8-sig")):
            if row["season_type"] != "REG":
                continue
            games.add(row["game_id"])
            if row["play_type"] != "pass" or not yes(row["complete_pass"]):
                continue
            if any(yes(row.get(key, "")) for key in ("two_point_attempt", "touchdown", "fumble")):
                continue
            try:
                air = int(float(row["air_yards"]))
            except ValueError:
                continue
            count(bands[depth_band(air)], row)
            if 15 <= air <= 34:
                count(yards[str(air)], row)
    if len(games) not in (271, 272):
        raise ValueError(f"Incomplete NFL season {year}: {len(games)} games")
    result[year] = {"games": len(games), "bands": bands, "yards": yards}
    for key, counts in bands.items():
        combined_bands[key].update(counts)
    for key, counts in yards.items():
        combined_yards[key].update(counts)
print(json.dumps({"seasons": result, "bands": combined_bands, "yards": combined_yards}, ensure_ascii=False))
