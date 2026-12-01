"""Measure actual coverage defenders between a scrambling QB and the goal when he crosses scrimmage."""
import argparse
import csv
import gzip
import json
from collections import defaultdict
from pathlib import Path
from statistics import median
import duckdb


def analyze(tracking, gamebook):
    db = duckdb.connect()
    db.execute("SET threads = 2")
    with gzip.open(gamebook, "rt", encoding="utf-8-sig") as file:
        plays = {(int(p["old_game_id"]), int(p["play_id"])):p for p in csv.DictReader(file)
                 if p["season_type"] == "REG" and p["qb_scramble"] == "1" and p["penalty"] == "0"
                 and p["two_point_attempt"] == "0" and p["play_type"] == "run"}
    db.execute("CREATE TABLE official(gameId BIGINT, playId INTEGER, goal INTEGER)")
    db.executemany("INSERT INTO official VALUES (?,?,?)",
                   [(g,p,int(v["yardline_100"])) for (g,p),v in plays.items()])
    def f(name):
        return (tracking / name).as_posix().replace("'","''")
    sql = f"""
        WITH runner AS (
            SELECT p.gameId,p.playId,p.ballCarrierDisplayName passer,p.defensiveTeam,
                   p.absoluteYardlineNumber AS spot,goal,t.frameId,t.x,t.y,
                   CASE WHEN t.playDirection='left' THEN -1 ELSE 1 END AS facing,
                   (t.x-p.absoluteYardlineNumber)*facing AS advance
            FROM read_parquet('{f("plays.parq")}') p JOIN official USING (gameId,playId)
            JOIN read_parquet('{f("tracking_all_weeks.parq")}') t USING (gameId,playId)
            WHERE p.foulName1 IS NULL AND p.ballCarrierId=t.nflId
        ), moments AS (
            SELECT *,lag(advance) OVER (PARTITION BY gameId,playId ORDER BY frameId) prior FROM runner
        ), crossing AS (
            SELECT * FROM moments WHERE prior<0 AND advance>=0
            QUALIFY row_number() OVER(PARTITION BY gameId,playId ORDER BY frameId)=1
        )
        SELECT c.gameId,c.playId,c.goal,c.passer,d.displayName, a.position,
               (d.x-c.spot)*c.facing AS depth,abs(d.y-c.y) AS offset,
               hypot(d.x-c.x,d.y-c.y) AS distance
        FROM crossing c JOIN read_parquet('{f("tracking_all_weeks.parq")}') d USING(gameId,playId,frameId)
        JOIN read_parquet('{f("players.parq")}') a USING(nflId)
        WHERE d.club=c.defensiveTeam ORDER BY c.gameId,c.playId,distance,d.nflId
    """
    rows = db.sql(sql.replace("hypot(d.x-c.x,d.y-c.y)", "sqrt(pow(d.x-c.x,2)+pow(d.y-c.y,2))")).fetchall()
    defenders = defaultdict(list)
    for g,p,goal,qb,name,position,depth,off,dist in rows:
        defenders[(g,p,goal,qb)].append((name,position,depth,off,dist))
    bins = defaultdict(lambda:defaultdict(list))
    examples = []
    for (game,play,goal,qb), defense in defenders.items():
        if len(defense)!=11:
            continue
        book = plays[game,play]
        won = book["rush_touchdown"]=="1"
        between = [d for d in defense if d[1] in ("CB","DB","SS","FS","S","LB","ILB","MLB","OLB")
                   and 0 <= d[2] <= goal and d[3] <= 5]
        group = "1-5" if goal<=5 else "6-10" if goal<=10 else "11-20" if goal<=20 else "21+"
        bins[group]["all"].append(won)
        bins[group]["named underneath DB/LB in corridor" if between else "no DB/LB in corridor"].append(won)
        if goal<=10 and len(examples)<30:
            examples.append({"game":game,"play":play,"clock":book["time"],"qb":qb,"goal":goal,"gain":int(book["yards_gained"]),
                             "td":won,"defender":between[0][0] if between else None,
                             "depth":round(between[0][2],2) if between else None,
                             "lateral":round(between[0][3],2) if between else None})
    return {"groups":{k:{s:{"plays":len(p),"TD":sum(p)} for s,p in v.items()} for k,v in bins.items()},"examples":examples}


if __name__=="__main__":
    p = argparse.ArgumentParser(description=__doc__)
    for name in ("tracking","gamebook","output"):
        p.add_argument(name,type=Path)
    args=p.parse_args()
    args.output.write_text(json.dumps(analyze(args.tracking,args.gamebook),indent=2)+"\n")
