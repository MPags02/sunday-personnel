"""Describe first lateral movement at 0.3 s in NFL interior fronts, without assigning intent or blame.

The 2024 NFL Big Data Bowl 2022 weeks 1-9 table uses the released tracking, players and
plays columns. Takes a local Parquet directory with the three files named below.
"""
import argparse
import json
from pathlib import Path

import duckdb

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("directory", type=Path)
parser.add_argument("--frames", type=int, choices=(3, 5), default=3,
                    help="Tenths of a second after the snap")
args = parser.parse_args()
db = duckdb.connect()
db.execute("SET threads=2")
directory = args.directory.resolve()
for name, filename in [("tracking", "tracking_all_weeks.parq"), ("people", "players.parq"), ("plays", "plays.parq")]:
    db.read_parquet(str(directory / filename)).create_view(name)
sql = """
WITH timing AS (
  SELECT p.gameId, p.playId, p.ballCarrierId, p.absoluteYardlineNumber los, p.defensiveTeam,
         min(t.frameId) FILTER (WHERE t.event='ball_snap') snap,
         min(t.frameId) FILTER (WHERE t.event='handoff') mesh,
         min(t.frameId) FILTER (WHERE t.event='first_contact') hit
  FROM plays p JOIN people b ON b.nflId=p.ballCarrierId JOIN tracking t
    ON t.gameId=p.gameId AND t.playId=p.playId AND t.nflId=p.ballCarrierId
  WHERE b.position='RB' AND p.passResult IS NULL AND p.foulName1 IS NULL
    AND t.event IN ('ball_snap','handoff','first_contact')
  GROUP BY ALL
), snaps AS (
  SELECT ti.*, dt.nflId, dt.x AS d0x, dt.y AS d0y, runner.x AS runnerX, runner.y AS runnerY
  FROM timing ti JOIN tracking dt ON dt.gameId=ti.gameId AND dt.playId=ti.playId AND dt.frameId=ti.snap
    AND dt.club=ti.defensiveTeam
  JOIN people person ON person.nflId=dt.nflId AND person.position IN ('DT','NT')
  JOIN tracking runner ON runner.gameId=ti.gameId AND runner.playId=ti.playId AND runner.frameId=ti.hit
    AND runner.nflId=ti.ballCarrierId
  WHERE ti.hit>=ti.mesh AND ti.mesh>ti.snap+3 AND abs(dt.x-ti.los)<=2
    AND EXISTS (SELECT 1 FROM tracking ol JOIN people lineman ON ol.nflId=lineman.nflId
        WHERE ol.gameId=ti.gameId AND ol.playId=ti.playId AND ol.frameId=ti.snap AND ol.club<>dt.club
        AND lineman.position IN ('C','G','OG') AND abs(dt.y-ol.y)<=1.25)
  QUALIFY row_number() OVER (PARTITION BY ti.gameId,ti.playId ORDER BY abs(dt.y-runner.y),dt.nflId)=1
), paired AS (
  SELECT s.*, abs(s.runnerY-s.d0y) trackYards,
         (step.y-s.d0y)*sign(s.runnerY-s.d0y) initialTravel,
         sqrt((atHit.x-s.runnerX)^2+(atHit.y-s.runnerY)^2) runnerDistance
  FROM snaps s
  JOIN tracking step ON step.gameId=s.gameId AND step.playId=s.playId AND step.frameId=s.snap+3 AND step.nflId=s.nflId
  JOIN tracking atHit ON atHit.gameId=s.gameId AND atHit.playId=s.playId AND atHit.frameId=s.hit AND atHit.nflId=s.nflId
)
SELECT CASE WHEN trackYards<=0.5 THEN '0–0.5' WHEN trackYards<=1.5 THEN '0.5–1.5'
            WHEN trackYards<=3 THEN '1.5–3' ELSE '3–5' END trackBand,
       CASE WHEN initialTravel < -0.10 THEN 'away' WHEN initialTravel > 0.10 THEN 'toward' ELSE 'within 0.1 yd' END direction,
       count(*) AS plays, median(abs(initialTravel)) AS medianTravel, quantile_cont(abs(initialTravel),0.9) AS p90Travel,
       count(*) FILTER(WHERE runnerDistance<=1.5) AS nearAtContact
FROM paired WHERE trackYards<=5 GROUP BY ALL ORDER BY 1,2
"""
result = db.execute(sql.replace("snap+3", "snap+" + str(args.frames)))
print(json.dumps([dict(zip((col[0] for col in result.description), row))
                  for row in result.fetchall()], indent=2, ensure_ascii=False))
