"""Measure the speed of the carrier on either side of a charted, missed first contact."""
import argparse
import json
from pathlib import Path

import duckdb

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("data", type=Path)
args = parser.parse_args()
db = duckdb.connect()
for table in ("tracking_all_weeks", "tackles", "plays"):
    path = str(args.data / (table + ".parq")).replace("'", "''")
    db.sql(f"CREATE VIEW {table} AS SELECT * FROM read_parquet('{path}')")
db.sql("""
CREATE TEMP TABLE measured AS
WITH tag AS (
  SELECT t.gameId, t.playId, t.frameId, t.nflId, t.x, t.y, t.club, t.s
  FROM tracking_all_weeks t JOIN plays p USING(gameId,playId)
  WHERE t.event='first_contact' AND t.nflId=p.ballCarrierId AND p.foulName1 IS NULL
  QUALIFY row_number() OVER(PARTITION BY t.gameId,t.playId ORDER BY t.frameId)=1
), close AS (
  SELECT c.*, t.nflId defender, t.displayName name, sqrt(pow(c.x-t.x,2)+pow(c.y-t.y,2)) distance,
  count(*) FILTER(WHERE sqrt(pow(c.x-t.x,2)+pow(c.y-t.y,2)) <= 1.5) OVER(PARTITION BY c.gameId,c.playId) crowd
  FROM tag c JOIN tracking_all_weeks t USING(gameId,playId,frameId) WHERE t.club != c.club AND lower(t.club) != 'football' AND t.nflId IS NOT NULL
  QUALIFY row_number() OVER(PARTITION BY c.gameId,c.playId ORDER BY distance,t.nflId)=1
)
SELECT c.gameId,c.playId,c.name,c.crowd, b.s beforeSpeed, c.s contactSpeed,a.s afterSpeed,
       lead.s laterSpeed, least(abs(a.dir-b.dir),360-abs(a.dir-b.dir)) AS angle,
       tc.pff_missedTackle missed, tc.tackle,tc.assist
FROM close c JOIN tackles tc ON(tc.gameId=c.gameId AND tc.playId=c.playId AND tc.nflId=c.defender)
JOIN tracking_all_weeks b ON(b.gameId=c.gameId AND b.playId=c.playId AND b.nflId=c.nflId AND b.frameId::INT=c.frameId::INT-3)
JOIN tracking_all_weeks a ON(a.gameId=c.gameId AND a.playId=c.playId AND a.nflId=c.nflId AND a.frameId::INT=c.frameId::INT+3)
LEFT JOIN tracking_all_weeks lead ON(lead.gameId=c.gameId AND lead.playId=c.playId AND lead.nflId=c.nflId AND lead.frameId::INT=c.frameId::INT+6)
WHERE c.distance <= 1.5 AND b.s>=3.5
""")
data = {}
for label, where in {
    "miss": "missed=1 AND tackle=0 AND assist=0",
    "miss without a second close opponent": "missed=1 AND tackle=0 AND assist=0 AND crowd=1",
    "named tackle": "missed=0 AND (tackle=1 OR assist=1)",
}.items():
    row = db.sql(f"""
    SELECT count(*), quantile_cont(beforeSpeed,0.5), quantile_cont(afterSpeed,0.5),
           quantile_cont(afterSpeed/beforeSpeed,[.1,.25,.5,.75,.9]),
           quantile_cont(laterSpeed/beforeSpeed,[.25,.5,.75]),
           quantile_cont(angle,[.25,.5,.75]), sum((afterSpeed < beforeSpeed * .8)::INT)
    FROM measured WHERE {where}
    """).fetchall()[0]
    data[label] = dict(zip(("n","beforeMedian","afterMedian","speedRatio","ratioAfterSixFrames","angleDegrees","lostAtLeastTwentyPct"),row))
print(json.dumps(data,indent=2))
