import argparse
import csv
import gzip
import json
from collections import defaultdict
from pathlib import Path
from statistics import median

import duckdb


def field_area(yards_to_goal):
    for limit, name in [(5, "opponent 1-5"), (10, "opponent 6-10"), (20, "opponent 11-20")]:
        if yards_to_goal <= limit:
            return name
    return "own-side to opponent 21"


def compare(engine, gamebooks, participation, pressured=False):
    samples = defaultdict(lambda: defaultdict(list))

    def add(label, goal, gain, score, first):
        for group in [field_area(goal), "all"]:
            samples[label][group].append((gain, score, first))

    with engine.open() as src:
        for row in csv.reader(src, delimiter="\t"):
            if row[4] == "scrambled" and row[5] == ("1" if pressured else "0"):
                gain = int(row[6])
                add("candidate", 100-int(row[12]), gain, int(row[7]) >= 6, gain >= int(row[11]))

    db = duckdb.connect()
    for year in range(2023, 2026):
        charts = participation / f"pbp_participation_{year}.parquet"
        pressures = {(int(g), int(p)): flag for g, p, flag in db.sql(
            "SELECT old_game_id,play_id,was_pressure FROM read_parquet(?)", params=[str(charts)]).fetchall()}
        with gzip.open(gamebooks / f"play_by_play_{year}.csv.gz", "rt", encoding="utf-8-sig") as src:
            for play in csv.DictReader(src):
                if (play["season_type"] != "REG" or play["qb_dropback"] != "1" or play["penalty"] != "0"
                        or play["two_point_attempt"] != "0" or play["qb_spike"] == "1" or play["qb_kneel"] == "1"
                        or play["play_type"] != "run" or play["qb_scramble"] != "1"):
                    continue
                key = int(play["old_game_id"]), int(play["play_id"])
                if pressures.get(key) is pressured:
                    add("2023-25 NFL", int(play["yardline_100"]), int(play["yards_gained"]),
                        play["rush_touchdown"] == "1", play["first_down_rush"] == "1")

    results = {}
    for label, areas in samples.items():
        results[label] = {}
        for area, plays in areas.items():
            gains, scores, firsts = zip(*plays)
            results[label][area] = {"runs":len(plays), "td":sum(scores), "firstDowns":sum(firsts),
                                    "yards":sum(gains), "median":median(gains), "zeroOrLoss":sum(g <= 0 for g in gains)}
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Compare ordinary scrambles by distance from the goal line.")
    for name in ["engine", "gamebooks", "participation", "output"]:
        parser.add_argument(name, type=Path)
    parser.add_argument("--pressured",action="store_true")
    args = parser.parse_args()
    args.output.write_text(json.dumps(compare(args.engine,args.gamebooks,args.participation,args.pressured),indent=2)+"\n")
