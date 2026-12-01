"""Count regular-season interceptions, distinct broken-up attempts, and the positions of named interceptors."""
import argparse
from collections import Counter
import csv
import gzip
import json
from pathlib import Path

def season(directory, year):
    with (directory / f"roster_{year}.csv").open(encoding="utf-8") as stream:
        positions = {r["gsis_id"]: r["position"] for r in csv.DictReader(stream) if r["gsis_id"]}
    teams, players, types = Counter(), Counter(), Counter()
    totals = Counter()
    depth, fieldDepth = {}, {}
    defended = Counter()
    with gzip.open(directory / f"play_by_play_{year}.csv.gz", "rt", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            if row["season_type"]!="REG" or row["play_type"]=="no_play" or row.get("two_point_attempt") in {"1", "1.0"}:
                continue
            if row["pass_attempt"] in {"1", "1.0"} and row.get("sack") not in {"1", "1.0"}:
                totals["attempts"]+=1
            targetDepth = row["air_yards"]
            bands = []
            if row["receiver_player_id"] and targetDepth and targetDepth != "NA" and row["pass_attempt"] in {"1","1.0"}:
                air = float(targetDepth)
                label = "behind line" if air < 0 else "0-5" if air <= 5 else "6-12" if air <= 12 else "13-19" if air <= 19 else "20+"
                bands.append(depth.setdefault(label, Counter()))
                if row["yardline_100"] not in {"", "NA"} and air < float(row["yardline_100"]):
                    bands.append(fieldDepth.setdefault(label, Counter()))
                for band in bands:
                    band["targets"] += 1
                    if row["interception"] in {"1","1.0"}: band["interceptions"] += 1
                    if row["complete_pass"] in {"1","1.0"}: band["catches"] += 1
            if row["interception"] not in {"1", "1.0"}:
                if row["pass_defense_1_player_id"] or row["pass_defense_2_player_id"]:
                    totals["brokenUpPasses"]+=1
                    defender = row["pass_defense_1_player_id"] or row["pass_defense_2_player_id"]
                    defended[positions.get(defender, "unlisted")] += 1
                    for band in bands: band["breakups"] += 1
                continue
            totals["interceptions"]+=1
            teams[row["defteam"]]+=1
            pid=row["interception_player_id"]
            players[pid]+=1
            types[positions.get(pid,"unlisted")]+=1
    return dict(year=year, totals=dict(totals), minClub=min(teams.values()), maxClub=max(teams.values()),
                topIndividual=max(players.values()), positions=dict(types), breakupsByPosition=dict(defended), depth=depth,
                fieldDepth=fieldDepth)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("directory",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args()
    a.output.write_text(json.dumps([season(a.directory,y) for y in range(2021,2026)],indent=2),encoding="utf-8")
