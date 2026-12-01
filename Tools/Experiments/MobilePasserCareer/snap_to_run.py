"""Join actual 2021 QB scrambles, PFF rush grades and tracked snap-to-run approach distances."""

import argparse
from collections import Counter
import csv
import json
from pathlib import Path
from statistics import median

import duckdb
from nfl import gamebook


def quoted(path):
    return str(path).replace("'", "''")


def analyze(tracking, pbp, roster):
    db = duckdb.connect()
    db.execute("SET threads=3")
    plays = gamebook(pbp)
    with roster.open(encoding="utf-8-sig", newline="") as source:
        names = {int(r["gsis_it_id"]): r["full_name"] for r in csv.DictReader(source) if r["gsis_it_id"]}
    db.execute("CREATE TABLE official (gameId BIGINT, playId BIGINT)")
    db.executemany("INSERT INTO official VALUES (?,?)", list(plays))
    # A rusher can be credited with a hurry without ever being physically close at the run tag.
    # Coverage players who earn a rush grade are included in the grading denominator.
    db.execute(f"""
        CREATE TABLE duties AS
        SELECT gameId, playId, cast(p.nflId AS BIGINT) id, pff_role role,
               try_cast(pff_hit AS INTEGER) AS hit, try_cast(pff_hurry AS INTEGER) AS hurry,
               try_cast(pff_sack AS INTEGER) AS sack
        FROM read_csv_auto('{quoted(tracking / 'scouting.csv.gz')}') p JOIN official USING (gameId,playId)
    """)
    db.execute("""
        CREATE TABLE grades AS
        SELECT gameId,playId,count(*) FILTER (WHERE role='Pass Rush') rushers,
               count(*) FILTER (WHERE role IN ('Pass Rush','Coverage') AND hit IS NOT NULL
                  AND hurry IS NOT NULL AND sack IS NOT NULL) graded,
               count(*) FILTER (WHERE role IN ('Pass Rush','Coverage')) chartedDefense,
               bool_or(hit=1 OR hurry=1 OR sack=1) AS defensivePressure,
               max(id) FILTER (WHERE role='Pass') AS qb
        FROM duties GROUP BY gameId,playId
    """)
    paths = sorted(tracking.glob("tracking_*.csv.gz"))
    schedule = {int(p.name.split("_")[-1].split(".")[0]) for p in paths}
    counts = Counter()
    for game, _ in plays:
        if game in schedule:
            counts["eligibleGamebook"] += 1
    counts["calendarGames"] = len(paths)
    counts["playsWithSomePffRoles"] = db.sql("SELECT count(*) FROM grades").fetchall()[0][0]
    db.execute(f"""
        CREATE TABLE track AS
        SELECT t.gameId,t.playId,try_cast(t.nflId AS BIGINT) AS id, frameId, playDirection, x,y,event
        FROM read_csv_auto('{quoted(tracking / "tracking_*.csv.gz")}', types={{'nflId':'VARCHAR'}}, sample_size=32) t
        JOIN grades g USING (gameId,playId)
    """)
    db.execute("""
        CREATE TABLE timeline AS
        SELECT gameId,playId,min(frameId) FILTER (WHERE event='ball_snap') AS snap,
               min(frameId) FILTER (WHERE event='autoevent_ballsnap') AS autoSnap,
               min(frameId) FILTER (WHERE event='run') AS run
        FROM track GROUP BY gameId,playId
    """)
    db.execute("""
        CREATE TABLE film AS
        SELECT t.gameId,t.playId,coalesce(snap,autoSnap) AS snap,run,t.frameId,g.defensivePressure,
               g.rushers,g.graded,g.chartedDefense,t.id,t.playDirection,t.x,t.y
        FROM track t JOIN timeline USING (gameId,playId) JOIN grades g USING (gameId,playId)
        WHERE t.id=g.qb AND t.frameId BETWEEN coalesce(snap,autoSnap) AND run
    """)
    db.execute("""
        CREATE TABLE nearest AS
        SELECT q.*,r.id defender, d.role, sqrt(pow(r.x-q.x,2)+pow(r.y-q.y,2)) AS distance,
               count(*) OVER (PARTITION BY q.gameId,q.playId,q.frameId) AS observedDefense
        FROM film q JOIN track r USING (gameId,playId,frameId)
        JOIN duties d ON q.gameId=d.gameId AND q.playId=d.playId AND r.id=d.id
        WHERE d.role IN ('Pass Rush','Coverage')
        QUALIFY row_number() OVER (PARTITION BY q.gameId,q.playId,q.frameId ORDER BY distance,r.id)=1
    """)
    sql = db.sql("""
        WITH line AS (
          SELECT m.gameId,m.playId,t.x FROM timeline m JOIN track t USING(gameId,playId)
          WHERE t.id IS NULL AND t.frameId=coalesce(m.snap,m.autoSnap)
        ), depth AS (
          SELECT n.*, (n.x-l.x)*(CASE WHEN n.playDirection='left' THEN -1 ELSE 1 END) AS qbDepth
          FROM nearest n JOIN line l USING(gameId,playId)
        ), history AS (
          SELECT gameId,playId,min(distance) FILTER (WHERE frameId>snap) AS nearestBeforeOrAtRun,
                 min(observedDefense) AS defendersEveryFrame,count(*) AS observedFrames,min(qbDepth) AS deepest
          FROM depth GROUP BY gameId,playId
        ), pairs AS (
          SELECT n.*, (n.x-l.x)*(CASE WHEN n.playDirection='left' THEN -1 ELSE 1 END) AS depth,
                 nearestBeforeOrAtRun, defendersEveryFrame, observedFrames,deepest,
                 earlier.defender AS earlierDefender, earlier.qbDepth AS halfSecondDepth
          FROM nearest n JOIN line l USING(gameId,playId) JOIN history USING (gameId,playId)
          LEFT JOIN depth earlier ON earlier.gameId=n.gameId AND earlier.playId=n.playId AND earlier.frameId=n.frameId-5
          WHERE n.run=n.frameId
        )
        SELECT gameId,playId,snap,run,id,defender,role,defensivePressure,rushers,graded,chartedDefense,
               distance,depth,nearestBeforeOrAtRun,defendersEveryFrame,observedFrames,earlierDefender,deepest,halfSecondDepth
        FROM pairs ORDER BY gameId,playId
    """)
    columns = sql.columns
    records = [dict(zip(columns,row)) for row in sql.fetchall()]
    # A snapshot of a receiver's spacing is observable even when the quarterback's read order is unknown.
    # Require the same receiver to keep his spacing on two frames, and exclude routes behind the line.
    spacings = db.sql("""
        WITH los AS (
            SELECT m.gameId,m.playId,t.x AS spot FROM timeline m JOIN track t USING(gameId,playId)
            WHERE t.id IS NULL AND t.frameId=coalesce(m.snap,m.autoSnap)
        ), windows AS (
            SELECT f.gameId,f.playId,f.frameId,f.run,a.id AS receiver,
                   (r.x-l.spot)*(CASE WHEN f.playDirection='left' THEN -1 ELSE 1 END) AS depth,
                   sqrt(pow(r.x-f.x,2)+pow(r.y-f.y,2)) AS throwDistance,
                   min(sqrt(pow(d.x-r.x,2)+pow(d.y-r.y,2))) AS nearest,
                   min(CASE WHEN (d.x-f.x)*(r.x-f.x)+(d.y-f.y)*(r.y-f.y)
                               BETWEEN 0 AND pow(r.x-f.x,2)+pow(r.y-f.y,2)
                       THEN abs((d.x-f.x)*(r.y-f.y)-(d.y-f.y)*(r.x-f.x)) /
                            nullif(sqrt(pow(r.x-f.x,2)+pow(r.y-f.y,2)),0) END) AS lane
            FROM film f JOIN los l USING(gameId,playId)
            JOIN track r USING(gameId,playId,frameId) JOIN duties a ON
                f.gameId=a.gameId AND f.playId=a.playId AND r.id=a.id AND a.role='Pass Route'
            JOIN track d ON d.gameId=f.gameId AND d.playId=f.playId AND d.frameId=f.frameId
            JOIN duties b ON d.gameId=b.gameId AND d.playId=b.playId AND d.id=b.id AND b.role IN ('Coverage','Pass Rush')
            WHERE f.frameId IN (f.run, f.run-5)
            GROUP BY ALL
        ), nearby AS (
            SELECT * FROM windows WHERE depth BETWEEN 0 AND 20 AND throwDistance<=30
        )
        SELECT a.gameId,a.playId,a.receiver,least(a.nearest,b.nearest) AS separation,
               least(coalesce(a.lane,100),coalesce(b.lane,100)) AS lineWidth
        FROM nearby a JOIN nearby b ON a.gameId=b.gameId AND a.playId=b.playId AND a.receiver=b.receiver
        WHERE a.frameId=a.run AND b.frameId=b.run-5
    """).fetchall()
    by_play = {}
    for game, play, receiver, separation, line_width in spacings:
        by_play.setdefault((game,play), []).append((receiver,separation,line_width))
    counts["withSnapAndRun"] = len(records)
    counts["completeElevenAndEveryFrame"] = sum(r["defendersEveryFrame"] == 11 and
        r["observedFrames"] == r["run"]-r["snap"]+1 for r in records)
    summary = {}
    for label, group in (
        ("noChartedPressure", [r for r in records if r["defensivePressure"] is False and r["graded"] == r["chartedDefense"]]),
        ("chartedPressure", [r for r in records if r["defensivePressure"] is True]),
        ("unknownPressure", [r for r in records if r["defensivePressure"] is None or
                             (not r["defensivePressure"] and r["graded"] < r["chartedDefense"])]),
    ):
        if not group:
            summary[label] = {"count": 0}
            continue
        samples = []
        for r in group[:8]:
            book = plays[r["gameId"],r["playId"]]
            samples.append({"game":r["gameId"], "play":r["playId"], "passer":names.get(r["id"], book["rusher_player_name"]),
                            "quarter":int(book["qtr"]), "clock":book["time"], "gain":int(book["yards_gained"]),
                            "nearestID":r["defender"], "nearestName":names.get(r["defender"]),
                            "role":r["role"], "nearestAtRun":round(r["distance"],2),
                            "depthAtRun":round(r["depth"],2), "snapToRunSeconds":round((r["run"]-r["snap"])/10,1)})
        summary[label] = {
            "count":len(group), "medianSnapToRunSeconds":median((r["run"]-r["snap"])/10 for r in group),
            "medianDeepestDrop":round(median(r["deepest"] for r in group),2),
            "medianClimbFromDeepest":round(median(r["depth"]-r["deepest"] for r in group),2),
            "medianClimbLastHalfSecond":round(median(r["depth"]-r["halfSecondDepth"] for r in group if r["halfSecondDepth"] is not None),2),
            "climbedTwoYardsFromDeepest":sum(r["depth"]-r["deepest"]>=2 for r in group),
            "medianQBDepthAtRun":round(median(r["depth"] for r in group),2),
            "medianNearestAtRun":round(median(r["distance"] for r in group),2),
            "nearestAtRunUnder2":sum(r["distance"]<2 for r in group),
            "nearestAtRunAtLeast4":sum(r["distance"]>=4 for r in group),
            "stayedAtLeast2_5ThroughRun":sum(r["nearestBeforeOrAtRun"]>=2.5 for r in group),
            "stayedAtLeast4ThroughRun":sum(r["nearestBeforeOrAtRun"]>=4 for r in group),
            "nearestAtRunWasCover":sum(r["role"]=="Coverage" for r in group),
            "changedNearestDuringLastHalfSecond":sum(r["earlierDefender"] is not None and
                r["earlierDefender"] != r["defender"] for r in group),
            "timeBinsSeconds":dict(Counter("under 2.5" if (r["run"]-r["snap"])<25 else
                "2.5 to <3.5" if (r["run"]-r["snap"])<35 else "3.5+" for r in group)),
            "examples":samples,
        }
        sample_space = [by_play.get((r["gameId"],r["playId"]), []) for r in group]
        route_examples = []
        for r, routes in zip(group, sample_space):
            sights = [(receiver,gap,width) for receiver,gap,width in routes if gap>=4 and width>=2]
            if sights and len(route_examples) < 5:
                receiver, gap, width = max(sights, key=lambda choice: choice[1])
                book = plays[(r["gameId"],r["playId"])]
                route_examples.append({"game":r["gameId"], "play":r["playId"], "passer":names.get(r["id"]),
                    "receiver":names.get(receiver), "quarter":int(book["qtr"]), "clock":book["time"],
                    "rushingYards":int(book["yards_gained"]), "minimumSeparationOnBothFrames":round(gap,2),
                    "minimumCorridorClearanceOnBothFrames":round(width,2)})
        summary[label]["receiverSpaceAtRunAndHalfSecondEarlier"] = {
            "atLeastOneEligibleRoute":sum(bool(routes) for routes in sample_space),
            "receiverAtLeastThreeYardsAway":sum(any(gap>=3 for _,gap,_ in routes) for routes in sample_space),
            "threeYardsAndTwoYardThrowCorridor":sum(any(gap>=3 and width>=2 for _,gap,width in routes) for routes in sample_space),
            "fourYardsAndTwoYardThrowCorridor":sum(any(gap>=4 and width>=2 for _,gap,width in routes) for routes in sample_space),
            "firstFiveExamples":route_examples,
        }
    return {"counts":dict(counts),"rushGrades":summary}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("tracking", "gamebook", "roster", "output"):
        parser.add_argument(name,type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(analyze(args.tracking,args.gamebook,args.roster),indent=2))
