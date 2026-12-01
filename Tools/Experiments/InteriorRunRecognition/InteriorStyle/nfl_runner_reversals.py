"""Measure direction reversals on marked RB handoffs. No scheme/assignment inferred."""
import argparse
import json
from pathlib import Path
import duckdb

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("directory", type=Path)
args = parser.parse_args()
db = duckdb.connect()
db.execute("set threads=2")
for name, filename in [("tracking", "tracking_all_weeks.parq"), ("people", "players.parq"), ("plays", "plays.parq")]:
    db.read_parquet(str(args.directory / filename)).create_view(name)
sql="""
with clocks as (
 select p.gameId,p.playId,p.ballCarrierId,p.absoluteYardlineNumber los,p.defensiveTeam,
        min(t.frameId) filter(where t.event='ball_snap') snap,
        min(t.frameId) filter(where t.event='handoff') mesh,
        min(t.frameId) filter(where t.event='first_contact') hit
 from plays p join people r on r.nflId=p.ballCarrierId join tracking t
      on t.gameId=p.gameId and t.playId=p.playId and t.nflId=r.nflId
 where r.position='RB' and p.passResult is null and p.foulName1 is null and
       t.event in ('ball_snap','handoff','first_contact')
 group by all
), tracks as (
 select c.*,ball.y midline,first.y meshY,press.y pressY,late.y contactY,
        sign(press.y-first.y) calledSide, case when press.playDirection='right' then 1 else -1 end dir
 from clocks c join tracking first on first.gameId=c.gameId and first.playId=c.playId
      and first.nflId=c.ballCarrierId and first.frameId=c.mesh
 join tracking press on press.gameId=c.gameId and press.playId=c.playId and press.nflId=c.ballCarrierId and press.frameId=c.mesh+3
 join tracking late on late.gameId=c.gameId and late.playId=c.playId and late.nflId=c.ballCarrierId and late.frameId=c.hit
 join tracking ball on ball.gameId=c.gameId and ball.playId=c.playId and lower(ball.displayName)='football' and ball.frameId=c.snap
 where c.mesh>c.snap+5 and c.hit>=c.mesh+6 and abs(press.y-first.y)>=0.45
), matched as (
 select tr.*,d.nflId did
 from tracks tr join tracking d on d.gameId=tr.gameId and d.playId=tr.playId and d.frameId=tr.snap and d.club=tr.defensiveTeam
 join people player on player.nflId=d.nflId and player.position in ('DT','NT')
 join tracking g on g.gameId=tr.gameId and g.playId=tr.playId and g.frameId=tr.snap and g.club<>d.club
 join people guardPlayer on guardPlayer.nflId=g.nflId and guardPlayer.position in ('G','OG')
 where (d.y-tr.midline)*tr.calledSide between -4 and -0.2 and abs(d.x-tr.los)<=2
       and (g.y-tr.midline)*tr.calledSide<0 and abs(g.y-d.y)<=1.5
 qualify row_number() over(partition by tr.gameId,tr.playId order by abs(g.y-d.y),abs(d.y-tr.midline),d.nflId,g.nflId)=1
), measured as (
 select m.*,(df.x-m.los)*m.dir upfieldAtHalf,
    (m.contactY-m.pressY)*m.calledSide afterPress, (m.pressY-m.meshY)*m.calledSide atPress
 from matched m
 join tracking df on df.gameId=m.gameId and df.playId=m.playId and df.frameId=m.snap+5 and df.nflId=m.did

)
select case when upfieldAtHalf< -0.5 then 'over 0.5 yd in backfield' when upfieldAtHalf<=0.5 then 'within 0.5 yd of line' else 'over 0.5 yd on defense side' end depthAtHalf,
     count(*) runs,count(*) filter(where afterPress< -0.75) reversed,
     quantile_cont(afterPress,0.5) medianLateralAfterPress,
     quantile_cont(atPress,0.5) medianFirstThreeFrames
from measured group by all order by 1
"""
query = db.execute(sql)
print(json.dumps([dict(zip((x[0] for x in query.description), row)) for row in query.fetchall()], indent=2))
