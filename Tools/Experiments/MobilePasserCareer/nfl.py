"""Match NFL tracking slide events and clean scramble gamebooks on their original game/play IDs."""

import argparse
from collections import Counter
import csv
import gzip
import json
from pathlib import Path
from statistics import median

import duckdb


def gamebook(path):
    with gzip.open(path, "rt", encoding="utf-8-sig") as stream:
        return {(int(p["old_game_id"]), int(p["play_id"])): p for p in csv.DictReader(stream)
                if p["season_type"] == "REG" and p["qb_scramble"] == "1" and p["penalty"] == "0"
                and p["two_point_attempt"] == "0" and p["play_type"] == "run"}


def study(tracking, pbp, participation):
    plays = gamebook(pbp / "play_by_play_2022.csv.gz")
    db = duckdb.connect()
    def path(name):
        return (tracking / name).as_posix().replace("'", "''")
    sql = f"""
        WITH moments AS (
          SELECT gameId, playId, frameId, nflId, x, y, club FROM read_parquet('{path('tracking_all_weeks.parq')}')
          WHERE event='qb_slide'
        ), nearest AS (
          SELECT p.gameId,p.playId,r.frameId, min(sqrt(pow(r.x-d.x,2)+pow(r.y-d.y,2))) yards
          FROM read_parquet('{path('plays.parq')}') p JOIN moments r USING(gameId,playId)
          JOIN moments d USING(gameId,playId,frameId)
          WHERE p.ballCarrierId=r.nflId AND p.defensiveTeam=d.club
          GROUP BY p.gameId,p.playId,r.frameId
          QUALIFY row_number() OVER (PARTITION BY p.gameId,p.playId ORDER BY r.frameId)=1
        )
        SELECT p.gameId,p.playId,p.ballCarrierDisplayName,n.yards
        FROM read_parquet('{path('plays.parq')}') p LEFT JOIN nearest n USING(gameId,playId)
        WHERE p.foulName1 IS NULL
        ORDER BY p.gameId, p.playId
    """
    breakdown = Counter()
    distances, gains, names, examples = [], [], Counter(), []
    for game, play, name, distance in db.sql(sql).fetchall():
        g = plays.get((game, play))
        if not g:
            continue
        down = int(g["down"])
        gain, needed = int(g["yards_gained"]), int(g["ydstogo"])
        label = "slide" if distance is not None else "other"
        breakdown[label] += 1
        breakdown[f"{label} down {down}"] += 1
        outcome = "converted" if gain >= needed else "short"
        breakdown[f"{label} {outcome}"] += 1
        breakdown[f"{label} {outcome} down {down}"] += 1
        if distance is not None:
            distances.append(distance)
            gains.append(gain)
            names[name] += 1
            if len(examples) < 14:
                examples.append({"game": game, "play": play, "carrier": name, "down": down, "needed": needed,
                                 "gained": gain, "nearestDefenderAtSlideYards": round(distance, 2)})
    pressure = {}
    for path in sorted(participation.glob("pbp_participation_*.parquet")):
        year = int(path.stem.split("_")[-1])
        game_plays = gamebook(pbp / f"play_by_play_{year}.csv.gz")
        known = {(int(g),int(p)):v for g,p,v in db.sql("select old_game_id,play_id,was_pressure from read_parquet(?)", params=[str(path)]).fetchall()}
        results = Counter("unknown" if known.get(key) is None else str(known[key]) for key in game_plays)
        pressure[year] = dict(results)
    return {"trackedCleanScrambles": sum(breakdown[k] for k in ("slide", "other")), "outcomes": dict(breakdown),
            "medianGainAtSlide": median(gains), "medianDefenderDistanceAtSlide": round(median(distances), 2),
            "namedPassers": dict(names.most_common()), "examples": examples, "gamebookScramblesByPressureFlag": pressure}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("tracking", "play_by_play", "participation", "output"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(study(args.tracking,args.play_by_play,args.participation), indent=2))
