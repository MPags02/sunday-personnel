"""Find logged safety/LB approaches to a scrambling QB before the whistle or goal plane."""
import argparse
from collections import Counter,defaultdict
import csv
import gzip
import json
from pathlib import Path
import duckdb

def observe(tracking,gamebook):
    db=duckdb.connect()
    db.execute("SET threads=2")
    with gzip.open(gamebook,"rt",encoding="utf-8-sig") as stream:
        games={(int(r["old_game_id"]),int(r["play_id"])):r for r in csv.DictReader(stream)
               if r["season_type"]=="REG" and r["qb_scramble"]=="1" and r["penalty"]=="0"
               and r["two_point_attempt"]=="0" and r["play_type"]=="run"}
    db.execute("CREATE TABLE official(gameId BIGINT,playId INTEGER,goal INTEGER)")
    db.executemany("INSERT INTO official VALUES (?,?,?)",[(g,p,int(r["yardline_100"])) for (g,p),r in games.items()])
    def file(name):
        return (tracking/name).as_posix().replace("'","''")
    sql=f"""
        WITH frames AS (
          SELECT p.gameId,p.playId,goal,p.ballCarrierDisplayName qb,p.defensiveTeam,
                 t.frameId,t.x,t.y,t.event,(t.x-p.absoluteYardlineNumber)*(CASE WHEN t.playDirection='left' THEN -1 ELSE 1 END) advance
          FROM read_parquet('{file("plays.parq")}') p JOIN official USING(gameId,playId)
          JOIN read_parquet('{file("tracking_all_weeks.parq")}') t USING(gameId,playId)
          WHERE p.foulName1 IS NULL AND t.nflId=p.ballCarrierId
        ), time AS (
          SELECT *,lag(advance) OVER(PARTITION BY gameId,playId ORDER BY frameId) previous FROM frames
        ), live AS (
          SELECT gameId,playId,min(frameId) FILTER(WHERE advance>=0 AND previous<0) crossing,
                 min(frameId) FILTER(WHERE event IN ('tackle','qb_slide','out_of_bounds','touchdown','fumble') OR advance>=goal) dead
          FROM time GROUP BY gameId,playId
        ), approach AS (
          SELECT f.gameId,f.playId,f.goal,f.qb,d.nflId,d.displayName,a.position,min(d.frameId) near,
                 min(sqrt(pow(f.x-d.x,2)+pow(f.y-d.y,2))) leastYards
          FROM frames f JOIN live USING(gameId,playId)
          JOIN read_parquet('{file("tracking_all_weeks.parq")}') d USING(gameId,playId,frameId)
          JOIN read_parquet('{file("players.parq")}') a USING(nflId)
          WHERE f.frameId BETWEEN crossing AND dead AND f.advance<=f.goal AND d.club=f.defensiveTeam
            AND pow(f.x-d.x,2)+pow(f.y-d.y,2)<=1.25*1.25
          GROUP BY ALL
        )
        SELECT r.*,coalesce(t.tackle,0),coalesce(t.assist,0),coalesce(t.pff_missedTackle,0)
        FROM approach r LEFT JOIN read_parquet('{file("tackles.parq")}') t USING(gameId,playId,nflId)
        ORDER BY gameId,playId,near,leastYards,nflId
    """
    rows=db.sql(sql).fetchall()
    plays=defaultdict(list)
    for row in rows:plays[row[:4]].append(row[4:])
    result=defaultdict(Counter)
    cases=[]
    for (g,p,goal,qb),field in plays.items():
        if goal>17:continue
        safeties=[r for r in field if r[2] in ("S","FS","SS")]
        linebackers=[r for r in field if r[2] in ("LB","ILB","MLB","OLB")]
        if not safeties:continue
        safety=safeties[0]
        if linebackers and linebackers[0][3]<=safety[3]:continue
        other=[r for r in field if r[0]!=safety[0]]
        label="safety first among all" if not other or all(r[3]>safety[3] for r in other) else "another defender at or before safety"
        tally=result[label]
        book=games[g,p]
        tally["plays"]+=1
        tally["safetyMadeOrAssistedTackle"]+=bool(safety[5] or safety[6])
        tally["safetyMissed"]+=bool(safety[7])
        tally["TD"]+=book["rush_touchdown"]=="1"
        cases.append({"game":g,"play":p,"clock":book["time"],"qb":qb,"goal":goal,"gain":int(book["yards_gained"]),
                      "TD":book["rush_touchdown"]=="1","safety":safety[1],"closestYards":round(safety[4],2),
                      "tackle":safety[5],"assist":safety[6],"miss":safety[7],"group":label})
    return {"summary":result,"actual":cases}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("tracking","gamebook","output"):
        p.add_argument(name,type=Path)
    args=p.parse_args()
    args.output.write_text(json.dumps(observe(args.tracking,args.gamebook),indent=2)+"\n")
