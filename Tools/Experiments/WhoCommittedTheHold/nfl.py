"""Count flags by roster position on single-foul NFL scrimmage plays with identifiable blockers."""
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
import re
import sys

FLAG = re.compile(r"penalty on ([A-Z]+)-(?:\d+-)?([\w.' -]+), offensive holding, (declined|\d+ yards?)", re.I)
def name_key(s):
    return re.sub(r"[^a-z]","",s.casefold())

def study(root):
    roles, name_ids = {}, defaultdict(set)
    for path in sorted(root.glob("roster_202[1-5].csv")):
        with path.open(encoding="utf-8-sig") as roster:
            for p in csv.DictReader(roster):
                year, pid = p["season"], p["gsis_id"]
                if not pid: continue
                roles[year,pid] = p["depth_chart_position"] or p["position"]
                for first in [p["first_name"],p["football_name"]]:
                    if first and p["last_name"]:
                        name_ids[year,p["team"],name_key(first[0]+p["last_name"])].add(pid)
    counts, positions, by_down, by_action, known_flags = Counter(), Counter(), defaultdict(Counter), defaultdict(Counter), {}
    seasons=set()
    for path in sorted(root.glob("play_by_play_202[1-5].csv.gz")):
        with gzip.open(path,"rt",encoding="utf-8-sig",newline="") as file:
            for p in csv.DictReader(file):
                year, text, team = p["season"], p["desc"], p["posteam"]
                if p["season_type"]!="REG" or p["down"] not in ("1","2","3","4"): continue
                match=FLAG.search(text)
                if not match or match[1].upper()!=team or len(re.findall("penalty on ",text,re.I))!=1: continue
                if re.search(r"\bpunt(?:s|ed|er)?\b|field goal|extra point|kickoff|kicks? off|offset",text,re.I): continue
                decision="declined" if match[3].lower()=="declined" else "accepted"
                pid=p["penalty_player_id"] if decision=="accepted" else None
                if not pid:
                    candidates=name_ids[year,team,name_key(match[2])]
                    if len(candidates)==1: pid=next(iter(candidates))
                position=roles.get((year,pid),"unmatched")
                seasons.add(year)
                counts[decision]+=1
                positions[position]+=1
                by_down[p["down"]][position]+=1
                action=text[:match.start()].casefold()
                if re.search(r"\bpass(?:es)?\b|\bsacked\b|\bscrambl(?:es|ed)\b",action):
                    group="dropback"
                elif re.search(r"\b(?:left|right) (?:guard|tackle|end)\b|\bup the middle\b|\bkneels\b",action):
                    group="run"
                else:
                    group="unclassified"
                by_action[group][position]+=1
                if position not in known_flags:
                    known_flags[position]={"game":p["game_id"],"play":int(p["play_id"]),
                                            "flagged":match[2],"team":team,"role":position}
    assert len(seasons)==5 and sum(counts.values())==sum(positions.values())
    return {"seasons":sorted(seasons),"denominator":sum(counts.values()),"decisions":counts,"roster_positions":positions,
            "by_down":by_down,"by_action":by_action,"first_witness_by_role":known_flags}

if __name__=="__main__":
    print(json.dumps(study(Path(sys.argv[1])),indent=2))
