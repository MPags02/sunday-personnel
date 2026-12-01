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
    with gzip.open(directory / f"play_by_play_{year}.csv.gz", "rt", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            if row["season_type"]!="REG" or row["play_type"]=="no_play" or row.get("two_point_attempt") in {"1", "1.0"}:
                continue
            if row["pass_attempt"] in {"1", "1.0"} and row.get("sack") not in {"1", "1.0"}:
                totals["attempts"]+=1
            if row["interception"] not in {"1", "1.0"}:
                if row["pass_defense_1_player_id"] or row["pass_defense_2_player_id"]:
                    totals["brokenUpPasses"]+=1
                continue
            totals["interceptions"]+=1
            teams[row["defteam"]]+=1
            pid=row["interception_player_id"]
            players[pid]+=1
            types[positions.get(pid,"unlisted")]+=1
    return dict(year=year, totals=dict(totals), minClub=min(teams.values()), maxClub=max(teams.values()),
                topIndividual=max(players.values()), positions=dict(types))

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("directory",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args()
    a.output.write_text(json.dumps([season(a.directory,y) for y in range(2021,2026)],indent=2),encoding="utf-8")
