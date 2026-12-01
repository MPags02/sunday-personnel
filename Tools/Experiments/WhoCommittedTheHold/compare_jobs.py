"""Reconcile player and team season lines, records and medical state in two finished signed careers."""
import argparse
import json
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/"Tools"))
from audit_simulation import read_career


def canonical(value, field=""):
    if isinstance(value, dict):
        return {k:canonical(v,k) for k,v in value.items()}
    if isinstance(value, list):
        if field in ("runs","locations"):
            assert len(value)%2==0 and len(set(value[::2]))==len(value)//2
            return {value[i]:canonical(value[i+1]) for i in range(0,len(value),2)}
        return [canonical(v) for v in value]
    return value


def compare(before, after):
    fields=("year","week","userClub","random","statistics","teamStatistics","schedule","injuriesByPlayer")
    a,b=(read_career(path,include_history=False) for path in (before,after))
    for field in fields:
        assert canonical(a.get(field))==canonical(b.get(field)),field
    return {"year":a["year"], "week":a["week"], "club":a["userClub"],
            "player_lines":len(a["statistics"]),"team_lines":len(a["teamStatistics"]),
            "league_schedule_entries":len(a["schedule"]), "verified":fields}


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original",type=Path)
    parser.add_argument("candidate",type=Path)
    args=parser.parse_args()
    print(json.dumps(compare(args.original,args.candidate),indent=2))
