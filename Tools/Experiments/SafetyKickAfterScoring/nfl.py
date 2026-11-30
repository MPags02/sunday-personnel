"""Trace the next live play and the receiving team's next snap after NFL safeties."""
import argparse
import csv
import gzip
import json
import re
from collections import Counter
from itertools import groupby
from pathlib import Path
from statistics import median


def records(path):
    opener=gzip.open if path.suffix == ".gz" else open
    with opener(path,"rt",encoding="utf-8-sig",newline="") as file:
        yield from csv.DictReader(file)


def compare(directory):
    result={}
    modern_returns=[]
    for year in range(2021,2026):
        jobs={r["gsis_id"]:r["position"] for r in records(directory/f"roster_{year}.csv")}
        kicks=[]
        for game_id, raw in groupby(records(directory/f"play_by_play_{year}.csv.gz"), key=lambda r:r["game_id"]):
            game=list(raw)
            if game[0]["season_type"] != "REG":
                continue
            for i,score in enumerate(game):
                if score["safety"] != "1" or score["play_type"]=="no_play" or score["two_point_attempt"]=="1":
                    continue
                live=[r for r in game[i+1:] if r["play_type"] not in ("no_play", "", "NA")][:3]
                if not live or live[0]["play_type"] != "kickoff":
                    continue
                kick=live[0]
                following=next((r for r in live[1:] if r["yardline_100"] not in ("NA","","0")
                                and r["posteam"]==kick["posteam"]),None)
                from20=re.search(r'kicks (\d+) yards from [A-Z]+ 20',kick["desc"])
                if year>=2024 and from20 and kick["penalty"]!="1" and kick["return_yards"] not in ("NA","","0"):
                    gained=int(kick["return_yards"])
                    modern_returns.append((gained,80-int(from20[1])+gained))
                kicks.append(dict(game=game_id, play=kick["play_id"], description=kick["desc"],
                    flight=int(from20[1]) if from20 else None,
                    position=jobs.get(kick["kicker_player_id"]),
                    nextSpot=100-int(float(following["yardline_100"])) if following else None))
        result[year]=dict(kicks=len(kicks), observedNext=sum(k["nextSpot"] is not None for k in kicks),
            at35=sum(k["nextSpot"]==35 for k in kicks),
            directSpecialists=Counter(k["position"] for k in kicks if k["flight"] is not None),
            flights=sorted(k["flight"] for k in kicks if k["flight"] is not None))
    result["cleanModernReturns"]=dict(count=len(modern_returns),
        medianReturn=median(r[0] for r in modern_returns),medianStart=median(r[1] for r in modern_returns))
    return result


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory",type=Path)
    print(json.dumps(compare(parser.parse_args().directory),indent=2))
