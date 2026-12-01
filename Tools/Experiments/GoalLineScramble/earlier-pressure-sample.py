"""Pool gamebook scrambles only within one 2021 PFF grading sample, separate from later FTN definitions."""
import argparse
from collections import defaultdict
import csv
import gzip
import json
from pathlib import Path
import duckdb


def observed(grades,books):
    db=duckdb.connect()
    sql="""
        SELECT gameId,playId,count(*) AS allRows,
               count(*) FILTER(WHERE try_cast(pff_hurry AS INTEGER) IS NOT NULL AND try_cast(pff_hit AS INTEGER) IS NOT NULL
                  AND try_cast(pff_sack AS INTEGER) IS NOT NULL) AS complete,
               bool_or(try_cast(pff_hurry AS INTEGER)=1 OR try_cast(pff_hit AS INTEGER)=1 OR try_cast(pff_sack AS INTEGER)=1) AS pressure
        FROM read_csv_auto(?) WHERE pff_role IN ('Pass Rush','Coverage')
        GROUP BY gameId,playId HAVING allRows=11 AND complete=11
    """
    graded={(int(g),int(p)):flag for g,p,_,_,flag in db.sql(sql,params=[str(grades)]).fetchall()}
    groups=defaultdict(lambda:{"runs":0,"td":0,"yards":0})
    with gzip.open(books,"rt",encoding="utf-8-sig") as source:
        for p in csv.DictReader(source):
            if p["season_type"]!="REG" or p["qb_scramble"]!="1" or p["penalty"]!="0" or p["two_point_attempt"]!="0" or p["play_type"]!="run":
                continue
            key=int(p["old_game_id"]),int(p["play_id"])
            if key not in graded:continue
            goal=int(p["yardline_100"])
            field="1-5" if goal<=5 else "6-10" if goal<=10 else "11-17" if goal<=17 else "18+"
            row=groups[("pressure" if graded[key] else "clean")+" "+field]
            row["runs"]+=1
            row["td"]+=int(p["rush_touchdown"])
            row["yards"]+=int(p["yards_gained"])
    return groups

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("grades","books","output"):
        p.add_argument(name,type=Path)
    a=p.parse_args()
    a.output.write_text(json.dumps(observed(a.grades,a.books),indent=2)+"\n")
