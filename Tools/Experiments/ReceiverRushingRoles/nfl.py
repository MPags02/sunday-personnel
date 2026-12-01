"""Count regular-season rushing attempts by receivers listed on the same club's season roster."""

import argparse
import csv
import gzip
import json
from collections import Counter
from pathlib import Path
from statistics import median


def season(folder, year):
    roster = {}
    with (folder / f"roster_{year}.csv").open(encoding="utf-8-sig") as source:
        for row in csv.DictReader(source):
            roster[row["gsis_id"], row["team"]] = (row["position"], row["full_name"])
    carries = Counter()
    clubs = set()
    touchdowns = 0
    with gzip.open(folder / f"play_by_play_{year}.csv.gz", "rt", encoding="utf-8") as source:
        for row in csv.DictReader(source):
            if row["season_type"] != "REG" or row["rush_attempt"] != "1" or row["play_type"] == "no_play":
                continue
            team = row["posteam"]
            position, name = roster.get((row["rusher_player_id"], team), ("", ""))
            if position == "WR":
                carries[name] += 1
                clubs.add(team)
                touchdowns += row["rush_touchdown"] == "1"
    return {
        "wr_rushes": sum(carries.values()),
        "receivers": len(carries),
        "teams": len(clubs),
        "td": touchdowns,
        "top": carries.most_common(3),
        "median_active_wr_carries": median(carries.values()),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    data = parser.parse_args().folder
    print(json.dumps({year: season(data, year) for year in range(2021, 2026)}, indent=2))
