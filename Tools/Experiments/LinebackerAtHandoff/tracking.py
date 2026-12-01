"""Measure a named inside linebacker's path from snap to first contact on RB handoffs."""

import argparse
from collections import Counter
import json
import math
from pathlib import Path
from statistics import median

import duckdb


def open_tracking(directory):
    db = duckdb.connect()
    db.execute("set threads=3")
    for table in ("players", "plays", "tackles", "tracking"):
        stem = "tracking_all_weeks" if table == "tracking" else table
        parquet = directory / (stem + ".parq")
        if parquet.exists():
            db.read_parquet(str(parquet)).create_view(table)
        else:
            csv = "tracking_week_*.csv" if table == "tracking" else table + ".csv"
            db.read_csv(str(directory / csv), na_values=["", "NA"]).create_view(table)
    return db


FRAMES = """
create temp table collisions as
with event_frames as (
    select t.gameId, t.playId,
        min(frameId) filter (where event in ('ball_snap','autoevent_ballsnap')) as snap,
        min(frameId) filter (where event='handoff') as mesh,
        min(frameId) filter (where event='first_contact') as hit
    from tracking t join plays p using (gameId,playId)
    join players rb on p.ballCarrierId=rb.nflId and rb.position='RB'
    where p.passResult is null and p.foulName1 is null
        and not contains(upper(p.playDescription),'FUMBLE')
    group by t.gameId,t.playId
    having snap < mesh and mesh <= hit and count(*) filter (where t.event like 'fumble%')=0
), carriers as (
    select f.*, p.ballCarrierId, p.ballCarrierDisplayName, p.defensiveTeam, p.possessionTeam,
        p.down,p.yardsToGo,p.playResult,p.offenseFormation,p.defendersInTheBox,
        p.absoluteYardlineNumber as scrimmage, p.playDescription,
        r.x as carrierX,r.y as carrierY,if(r.playDirection='right',1,-1) as sign
    from event_frames f join plays p using(gameId,playId)
    join tracking r on r.gameId=f.gameId and r.playId=f.playId
        and r.frameId=f.hit and r.nflId=p.ballCarrierId
), nearest as (
    select c.*, t.nflId as tackler,t.displayName as name,d.position,
        sqrt(pow(t.x-c.carrierX,2)+pow(t.y-c.carrierY,2)) as distance
    from carriers c join tracking t on c.gameId=t.gameId and c.playId=t.playId
        and c.hit=t.frameId and c.defensiveTeam=t.club
    join players d on d.nflId=t.nflId
    qualify row_number() over(partition by c.gameId,c.playId order by distance,t.nflId)=1
)
select n.* from nearest n join tackles k on n.gameId=k.gameId and n.playId=k.playId
    and n.tackler=k.nflId
where distance<=1.5 and (k.tackle=1 or k.assist=1)
"""


GEOMETRY = """
with linebackers as (
    select c.*, l.nflId as lb, l.displayName as linebacker, l.s as snapSpeed,
        l.x as snapX, l.y as snapY, lm.x as meshX,lm.y as meshY, lm.s as meshSpeed,
        r.x as backX, r.y as backY
    from collisions c join tracking l on c.gameId=l.gameId and c.playId=l.playId
        and c.snap=l.frameId and c.defensiveTeam=l.club
    join players roster on l.nflId=roster.nflId and roster.position in ('ILB','MLB')
    join tracking lm on lm.gameId=c.gameId and lm.playId=c.playId and lm.nflId=l.nflId
        and lm.frameId=c.mesh
    join tracking r on r.gameId=c.gameId and r.playId=c.playId and r.nflId=c.ballCarrierId
        and r.frameId=c.mesh
), nearest_blocker as (
    select l.*, b.displayName as blocker,
        sqrt(pow(b.x-l.meshX,2)+pow(b.y-l.meshY,2)) as blockerDistance
    from linebackers l join tracking b on b.gameId=l.gameId and b.playId=l.playId
        and b.club=l.possessionTeam and b.frameId=l.mesh
    join players p on p.nflId=b.nflId and p.position in ('C','G','T','OT','OG','TE','FB')
    qualify row_number() over(partition by l.gameId,l.playId,l.lb order by blockerDistance,b.nflId)=1
)
select gameId,playId,linebacker,ballCarrierDisplayName as runner,position,lb=tackler as winner,
    playResult,down,yardsToGo,offenseFormation,defendersInTheBox,
    sign*(snapX-scrimmage) as snapDepth,sign*(meshX-scrimmage) as meshDepth,
    sign*(carrierX-scrimmage) as hitDepth,abs(snapY-carrierY) as snapLateral,
    abs(meshY-carrierY) as meshLateral,sign*(snapX-meshX) as downhillByMesh,
    sign*(meshX-backX) as gapToBackAtMesh,meshSpeed,
    (mesh-snap)/10.0 as timeToMesh,(hit-mesh)/10.0 as timeAfterMesh,
    blocker,blockerDistance,playDescription
from nearest_blocker order by gameId,playId,lb
"""


def describe(rows):
    metrics = ("snapDepth","meshDepth","hitDepth","snapLateral","meshLateral",
               "downhillByMesh","gapToBackAtMesh","meshSpeed","timeToMesh",
               "timeAfterMesh","blockerDistance")
    return {
        "observations": len(rows),
        "median": {name: round(median(r[name] for r in rows), 2) for name in metrics},
        "started_at_or_within_two": sum(r["snapDepth"]<=2 for r in rows),
        "started_four_or_more": sum(r["snapDepth"]>=4 for r in rows),
        "at_or_behind_line_at_handoff": sum(r["meshDepth"]<=0 for r in rows),
        "closed_one_yard_by_handoff": sum(r["downhillByMesh"]>=1 for r in rows),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("data",type=Path,help="NFL 2024 Big Data Bowl CSVs, or the equivalent Parquets")
    args = parser.parse_args()
    db = open_tracking(args.data)
    db.execute(FRAMES)
    result = db.execute(GEOMETRY)
    columns = [field[0] for field in result.description]
    rows = [dict(zip(columns,row)) for row in result.fetchall()]
    winners = [r for r in rows if r["winner"]]
    losses = [r for r in winners if r["playResult"]<0]
    loss_keys = {(r["gameId"],r["playId"]) for r in losses}
    groups = {
        "inside_linebacker_loss": losses,
        "inside_linebacker_0_to_2": [r for r in winners if 0<=r["playResult"]<=2],
        "inside_linebacker_3_plus": [r for r in winners if r["playResult"]>=3],
        "other_inside_linebackers_on_same_losses": [
            r for r in rows if (r["gameId"],r["playId"]) in loss_keys and not r["winner"]],
    }
    for label, subgroup in (("shotgun",lambda r:r["offenseFormation"]=="SHOTGUN"),
                            ("not_short_yardage",lambda r:r["yardsToGo"]>2),
                            ("six_or_fewer_in_box",lambda r:r["defendersInTheBox"] is not None and r["defendersInTheBox"]<=6)):
        for name in ("inside_linebacker_loss","inside_linebacker_3_plus"):
            groups[name+"_"+label] = [r for r in groups[name] if subgroup(r)]
    counts = db.sql("""
        select position,count(*) from collisions where playResult<0 group by position order by position
    """).fetchall()
    beyond_short_yardage = [r for r in winners if r["yardsToGo"]>2]
    def depth(row):
        y = row["hitDepth"]
        return int(math.copysign(math.floor(abs(y)+0.5),y))
    primary_first_contact = {
        "all":dict(sorted(Counter(depth(r) for r in beyond_short_yardage).items())),
        "ended_in_loss":dict(sorted(Counter(depth(r) for r in beyond_short_yardage if r["playResult"]<0).items())),
    }
    witnesses = []
    for label,predicate in (("from_depth",lambda r:r["snapDepth"]>=4 and r["downhillByMesh"]>=2),
                            ("at_line",lambda r:r["snapDepth"]<=1.5),
                            ("positive_from_depth",lambda r:r["snapDepth"]>=4 and r["playResult"]>=5)):
        eligible = winners if label=="positive_from_depth" else losses
        row = next(r for r in eligible if predicate(r))
        witnesses.append({"case":label,**{key:round(value,2) if isinstance(value,float) else value
            for key,value in row.items() if key not in ("winner","position")}})
    print(json.dumps({
        "losses_by_nearest_credited_position":dict(counts),
        "groups":{key:describe(group) for key,group in groups.items() if group},
        "credited_inside_linebacker_depth_with_more_than_two_to_go":primary_first_contact,
        "witnesses":witnesses,
    },indent=2))


if __name__=="__main__":
    main()
