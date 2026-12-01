"""Measure tracked run and line-crossing frames without assigning an earlier pressure flag."""

import argparse
from collections import Counter
import json
from pathlib import Path
from statistics import median

import duckdb
from nfl import gamebook


def witness(tracking, pbp):
    plays = gamebook(pbp)
    db = duckdb.connect()
    db.execute("CREATE TABLE official(gameId BIGINT, playId INTEGER)")
    db.executemany("INSERT INTO official VALUES (?, ?)", list(plays))
    folder = tracking.as_posix().replace("'", "''")
    chart = db.sql(f"""
        WITH runners AS (
            SELECT p.gameId, p.playId, p.ballCarrierDisplayName AS passer, p.defensiveTeam,
                   t.playDirection, t.frameId, t.event, t.x, t.y,
                   (t.x - p.absoluteYardlineNumber) *
                      (CASE WHEN t.playDirection = 'left' THEN -1 ELSE 1 END) AS depth,
                   bool_or(t.event = 'ball_snap') OVER (PARTITION BY p.gameId, p.playId) AS sawSnap
            FROM read_parquet('{folder}/plays.parq') p
            JOIN official USING (gameId, playId)
            JOIN read_parquet('{folder}/tracking_all_weeks.parq') t USING (gameId, playId)
            WHERE p.foulName1 IS NULL AND t.nflId = p.ballCarrierId
        ), steps AS (
            SELECT *, lag(depth) OVER (PARTITION BY gameId, playId ORDER BY frameId) AS previous
            FROM runners
        ), moments AS (
            SELECT *, 'crossing' AS moment FROM steps WHERE depth >= 0 AND previous < 0
            UNION ALL
            SELECT *, 'run' AS moment FROM steps WHERE event = 'run'
        ), nearest AS (
            SELECT m.gameId, m.playId, m.moment, m.passer, m.sawSnap, m.playDirection,
                   m.frameId, m.depth, t.displayName AS defender, a.position,
                   sqrt(pow(t.x - m.x, 2) + pow(t.y - m.y, 2)) AS distance
            FROM moments m
            JOIN read_parquet('{folder}/tracking_all_weeks.parq') t USING (gameId, playId, frameId)
            JOIN read_parquet('{folder}/players.parq') a USING (nflId)
            WHERE t.club = m.defensiveTeam
            QUALIFY row_number() OVER (
                PARTITION BY m.gameId, m.playId, m.moment ORDER BY m.frameId, distance, t.nflId
            ) = 1
        )
        SELECT * FROM nearest ORDER BY gameId, playId, moment
    """)
    fields = chart.columns
    records = [dict(zip(fields, row)) for row in chart.fetchall()]
    summary = {}
    for moment in ("crossing", "run"):
        group = [row for row in records if row["moment"] == moment]
        gaps = [row["distance"] for row in group]
        summary[moment] = {
            "count": len(group),
            "sawASnap": sum(bool(row["sawSnap"]) for row in group),
            "fieldDirection": dict(Counter(row["playDirection"] for row in group)),
            "medianNearestDefenderYards": round(median(gaps), 2),
            "nearestUnderTwoYards": sum(gap < 2 for gap in gaps),
            "nearestAtLeastFourYards": sum(gap >= 4 for gap in gaps),
            "medianDepthRelativeToLine": round(median(row["depth"] for row in group), 2),
            "nearestPosition": dict(Counter(row["position"] for row in group)),
        }
    tracked = {}
    for row in records:
        key = row["gameId"], row["playId"]
        tracked.setdefault(key, {})[row["moment"]] = row
    pairs = [moments for moments in tracked.values() if "run" in moments and "crossing" in moments]
    frames = [pair["crossing"]["frameId"] - pair["run"]["frameId"] for pair in pairs]
    summary["observedBoth"] = {
        "count": len(pairs),
        "runEventBeforeCrossing": sum(delay > 0 for delay in frames),
        "runEventAtCrossing": sum(delay == 0 for delay in frames),
        "runEventAfterCrossing": sum(delay < 0 for delay in frames),
        "sameNearestDefender": sum(p["run"]["defender"] == p["crossing"]["defender"] for p in pairs),
        "nearestWentFromUnderTwoToAtLeastFour": sum(
            p["run"]["distance"] < 2 and p["crossing"]["distance"] >= 4 for p in pairs
        ),
        "nearestWentFromAtLeastFourToUnderTwo": sum(
            p["run"]["distance"] >= 4 and p["crossing"]["distance"] < 2 for p in pairs
        ),
        "examples": [],
    }
    for pair in pairs[:12]:
        crossing = pair["crossing"]
        book = plays[(crossing["gameId"], crossing["playId"])]
        summary["observedBoth"]["examples"].append({
            "game": crossing["gameId"], "play": crossing["playId"],
            "passer": crossing["passer"], "direction": crossing["playDirection"],
            "quarter": int(book["qtr"]), "clock": book["time"], "gain": int(book["yards_gained"]),
            **{kind: {"frame": row["frameId"], "depth": round(row["depth"], 2),
                      "nearest": row["defender"], "distance": round(row["distance"], 2)}
               for kind, row in pair.items()},
        })
    return summary


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("tracking", "gamebook", "output"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(witness(args.tracking, args.gamebook), indent=2))
