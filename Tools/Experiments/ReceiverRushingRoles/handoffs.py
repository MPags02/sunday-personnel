"""Find tracked WR handoffs and separate a receiver already traveling across the field at the snap."""

import argparse
import json
from collections import Counter
from pathlib import Path
from statistics import median

import duckdb


def study(folder):
    db = duckdb.connect()
    for name in ("plays", "tracking", "players", "tackles"):
        stem = "tracking_all_weeks" if name == "tracking" else name
        p = folder / (stem + ".parq")
        if p.exists():
            db.read_parquet(str(p)).create_view(name)
        else:
            csv = "tracking_week_*.csv" if name == "tracking" else name + ".csv"
            db.read_csv(str(folder / csv), na_values=["", "NA"]).create_view(name)
    result = db.execute("""
    with wr as (
        select p.*,b.displayName as runner from plays p join players b on b.nflId=p.ballCarrierId
        where b.position='WR' and p.passResult is null and p.foulName1 is null
    ), frames as (
        select p.gameId,p.playId,
            min(t.frameId) filter(where event in ('ball_snap','autoevent_ballsnap')) snap,
            min(t.frameId) filter(where event='handoff') mesh
        from wr p join tracking t using(gameId,playId) group by all
    )
    select p.gameId,p.playId,p.runner,p.playResult,p.offenseFormation,p.playDescription,
        r.y-ball.y as snapWidth,r.s as snapSpeed,(r1.y-r.y)*5 as acrossAtSnap,
        if(r.playDirection='right',1,-1)*(r.x-p.absoluteYardlineNumber) snapDepth,
        (f.mesh-f.snap)/10.0 as meshSeconds,m.y-ball.y as meshWidth,
        if(r.playDirection='right',1,-1)*(m.x-p.absoluteYardlineNumber) as meshDepth
    from wr p join frames f using(gameId,playId)
    join tracking r on f.gameId=r.gameId and f.playId=r.playId and r.frameId=f.snap and r.nflId=p.ballCarrierId
    join tracking r1 on f.gameId=r1.gameId and f.playId=r1.playId and r1.frameId=f.snap+2 and r1.nflId=p.ballCarrierId
    join tracking ball on f.gameId=ball.gameId and f.playId=ball.playId and ball.frameId=f.snap and ball.club='football'
    left join tracking m on f.gameId=m.gameId and f.playId=m.playId and m.frameId=f.mesh and m.nflId=p.ballCarrierId
    order by p.gameId,p.playId
    """)
    columns = [field[0] for field in result.description]
    rows = [dict(zip(columns, row)) for row in result.fetchall()]
    handoffs = [
        r for r in rows if r["meshSeconds"] is not None and r["meshSeconds"] >= 0
    ]
    moving = [r for r in handoffs if abs(r["acrossAtSnap"]) >= 3]
    db.execute("create temp table motions(gameId bigint,playId bigint)")
    db.executemany(
        "insert into motions values (?,?)", [(r["gameId"], r["playId"]) for r in moving]
    )
    initial = db.execute("""
    with hits as (
      select t.gameId,t.playId,p.ballCarrierId,p.defensiveTeam,p.playResult,
          if(t.playDirection='right',1,-1)*(t.x-p.absoluteYardlineNumber) depth,t.x,t.y,t.frameId
      from motions m join plays p using(gameId,playId) join tracking t using(gameId,playId)
      where t.nflId=p.ballCarrierId and t.event='first_contact'
      qualify row_number() over(partition by t.gameId,t.playId order by t.frameId)=1
    ), nearest as (
      select h.*,a.position,sqrt(pow(t.x-h.x,2)+pow(t.y-h.y,2)) distance,t.nflId
      from hits h join tracking t using(gameId,playId,frameId)
      join players a on a.nflId=t.nflId where t.club=h.defensiveTeam
      qualify row_number() over(partition by t.gameId,t.playId order by distance,t.nflId)=1
    ) select n.depth,n.position,n.playResult from nearest n join tackles k using(gameId,playId,nflId)
      where n.distance<=1.5 and (k.tackle=1 or k.assist=1 or k.pff_missedTackle=1)
    """).fetchall()
    depths = Counter(
        "behind" if d < -0.5 else "0–2" if d < 2.5 else "3–7" if d < 7.5 else "8+"
        for d, _, _ in initial
    )
    firsts = Counter(position for _, position, _ in initial)

    def summary(group):
        measures = (
            "snapSpeed",
            "snapDepth",
            "snapWidth",
            "acrossAtSnap",
            "meshSeconds",
            "meshDepth",
            "meshWidth",
            "playResult",
        )
        wide = {"snapWidth", "acrossAtSnap", "meshWidth"}
        return {
            "plays": len(group),
            "medians": {
                key: round(
                    median(abs(r[key]) if key in wide else r[key] for r in group), 2
                )
                for key in measures
            }
            if group
            else {},
            "losses": sum(r["playResult"] < 0 for r in group),
            "twenty_plus": sum(r["playResult"] >= 20 for r in group),
            "forty_plus": sum(r["playResult"] >= 40 for r in group),
            "touchdown_descriptions": sum(
                "TOUCHDOWN" in r["playDescription"] for r in group
            ),
            "yards_per_carry": round(
                sum(r["playResult"] for r in group) / len(group), 2
            ),
            "most_handoffs": Counter(r["runner"] for r in group).most_common(8),
        }

    return {
        "with_snap": len(rows),
        "handoffs": summary(handoffs),
        "moving_across_at_snap": summary(moving),
        "nearest_credited_contact_on_moving_handoffs": {
            "recorded": len(initial),
            "by_depth": dict(depths),
            "by_position": dict(firsts),
        },
        "witnesses": [
            {k: round(v, 2) if isinstance(v, float) else v for k, v in r.items()}
            for r in moving[:5]
        ],
    }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("data", type=Path)
    print(json.dumps(study(cli.parse_args().data), indent=2))
