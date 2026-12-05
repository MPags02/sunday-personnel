import csv
import gzip
import io
import json
from collections import Counter, defaultdict
from urllib.request import urlopen

base = "https://github.com/nflverse/nflverse-data/releases/download/pbp/"
years = (2022, 2023, 2024, 2025)
output = {}
totals = defaultdict(Counter)
for year in years:
    bins = defaultdict(Counter)
    with urlopen(base + f"play_by_play_{year}.csv.gz", timeout=45) as source:
        for row in csv.DictReader(io.TextIOWrapper(gzip.GzipFile(fileobj=source), encoding="utf-8-sig")):
            if row["season_type"] != "REG" or row["play_type"] != "pass" or row["complete_pass"] not in ("1", "1.0"):
                continue
            if row["two_point_attempt"] in ("1", "1.0") or row["touchdown"] in ("1", "1.0"):
                continue
            try:
                air = float(row["air_yards"])
            except ValueError:
                continue
            if air < 20:
                continue
            defense = row["defteam"]
            solo = any(row[f"solo_tackle_{index}_player_id"] and row[f"solo_tackle_{index}_team"] == defense for index in (1, 2))
            joined = any(row[f"tackle_with_assist_{index}_player_id"] and row[f"tackle_with_assist_{index}_team"] == defense for index in (1, 2))
            helper = any(row[f"assist_tackle_{index}_player_id"] and row[f"assist_tackle_{index}_team"] == defense for index in (1, 2, 3, 4))
            band = "20–29" if air < 30 else "30+"
            bins[band]["completions"] += 1
            bins[band]["tackled"] += int(solo or joined or helper)
            bins[band]["assisted"] += int(joined or helper)
    output[year] = bins
    for band, counts in bins.items():
        totals[band].update(counts)
print(json.dumps({"seasons": output, "total": totals}, indent=2, ensure_ascii=False))
