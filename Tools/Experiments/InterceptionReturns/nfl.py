"""Clean scrimmage interceptions with a stated catch spot and credited return yards, 2021–25."""
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
import re
import sys

SPOT=re.compile(r"INTERCEPTED by .*? at (?:(?P<club>[A-Z]{2,3}) (?P<yard>-?\d+)|(?P<fifty>50))\b")
def band(n):
    if n < 0: return "negative"
    if n == 0: return "0"
    if n <= 6: return "1-6"
    if n <= 13: return "7-13"
    if n <= 19: return "14-19"
    if n <= 39: return "20-39"
    if n <= 70: return "40-70"
    return "71+"

def audit(folder):
    roles={}
    for f in sorted(folder.glob("roster_202[1-5].csv")):
        with f.open(encoding="utf-8-sig") as data:
            for p in csv.DictReader(data):
                if p["gsis_id"]:
                    roles[p["season"],p["gsis_id"]]=p["depth_chart_position"] or p["position"]
    totals,field,non_scoring,by_role,ending=Counter(),Counter(),Counter(),defaultdict(Counter),Counter()
    samples={}
    for f in sorted(folder.glob("play_by_play_202[1-5].csv.gz")):
        with gzip.open(f,"rt",encoding="utf-8-sig",newline="") as data:
            for r in csv.DictReader(data):
                if r["season_type"]!="REG" or r["interception"]!="1" or r["two_point_attempt"]=="1": continue
                totals["official_interceptions"]+=1
                if (r["penalty"]=="1" or "PENALTY" in r["desc"].upper() or
                    r["fumble"]=="1" or r["lateral_return"]=="1" or r["lateral_interception_player_id"]):
                    totals["foul_fumble_or_lateral"]+=1
                    continue
                spot=SPOT.search(r["desc"])
                if not spot or not r["return_yards"] or not r["interception_player_id"]:
                    totals["unknown_spot_yards_or_defender"]+=1
                    continue
                yards=int(r["return_yards"])
                team=r["defteam"]
                start=50 if spot["fifty"] else int(spot["yard"])
                if not spot["fifty"] and spot["club"]!=team:
                    if spot["club"]!=r["posteam"]:
                        totals["unknown_team_spelling"]+=1
                        continue
                    start=100-start
                td=r["return_touchdown"]=="1"
                touchback=r["touchback"]=="1" or "Touchback" in r["desc"]
                role=roles.get((r["season"],r["interception_player_id"]),"unmatched")
                key="end zone" if start<=0 else "opponent goal" if start>=100 else "field"
                totals[key]+=1
                if key=="field":
                    field[band(yards)]+=1
                    by_role[role][band(yards)]+=1
                    if td:totals["field pick-six"]+=1
                    else:non_scoring[band(yards)]+=1
                elif key=="end zone":
                    ending["touchback" if touchback else "return touchdown" if td else "ran out of end zone" if yards>0 else "other"]+=1
                witness=(key,"touchback" if touchback else "touchdown" if td else band(yards))
                if witness not in samples:
                    samples[witness]={"game":r["game_id"],"play":int(r["play_id"]),"who":r["interception_player_name"],
                                     "position":role,"catch_own_yard":start,"credited_return":yards,"touchdown":td}
    assert sum(field.values())==totals["field"]
    assert sum(ending.values())==totals["end zone"]
    return {"counts":totals,"field_of_play_returns":field,"non_scoring_field_returns":non_scoring,"field_returns_by_position":by_role,
            "end_zone_outcomes":ending,"first_examples":list(samples.values())}

if __name__=="__main__":
    print(json.dumps(audit(Path(sys.argv[1])),indent=2))
