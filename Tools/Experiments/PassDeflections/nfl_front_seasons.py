"""Count gamebook pass defenses by listed linemen, with distinct tippers and interceptors."""
from collections import Counter
from pathlib import Path
import argparse
import csv
import gzip
import json

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("folder", type=Path)
args = parser.parse_args()
output = []
for year in range(2021,2026):
    with (args.folder/f"roster_{year}.csv").open(encoding="utf-8-sig") as f:
        roster = {r["gsis_id"]:(r["full_name"],r["position"]) for r in csv.DictReader(f) if r["gsis_id"]}
    counts, by_position, credited, picks, clubs = Counter(), Counter(), Counter(), Counter(), Counter()
    with gzip.open(args.folder/f"play_by_play_{year}.csv.gz","rt",encoding="utf-8-sig") as f:
        for p in csv.DictReader(f):
            if p["season_type"]!="REG" or p["pass_attempt"]!="1" or p["sack"]=="1" or p["penalty"]=="1" or p["two_point_attempt"]=="1" or p["qb_spike"]=="1":
                continue
            counts["throws"]+=1
            ids={p["pass_defense_1_player_id"],p["pass_defense_2_player_id"]}
            if p["interception_player_id"]: ids.add(p["interception_player_id"])
            front = {i for i in ids if roster.get(i,("",""))[1] in {"DE","DT","NT","DL"}}
            if not front: continue
            counts["throws with a credited DE/DT/NT"]+=1
            clubs[p["defteam"]]+=1
            if p["interception"]=="1":
                counts["interceptions with a front player credited"]+=1
            for who in front:
                name, pos=roster[who]
                by_position[pos]+=1
                credited[name]+=1
                if p["interception_player_id"]==who:
                    picks[name]+=1
                elif p["interception"]=="1":counts["separate credited front player and catcher"]+=1
    output.append(dict(year=year,counts=counts,positions=by_position,clubs=clubs,
                       defenders=sorted(credited.items(),key=lambda r:(-r[1],r[0])),interceptors=dict(picks)))
print(json.dumps(output,indent=2))
