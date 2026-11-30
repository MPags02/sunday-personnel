"""Measure QB depth and movement before first pressure on named, awarded sacks."""
import argparse
import csv
import gzip
import math
from collections import defaultdict
from itertools import groupby
import json
from pathlib import Path


def rows(path):
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", encoding="utf-8-sig", newline="") as f:
        yield from csv.DictReader(f)


def run(args):
    players = [r for r in rows(args.roster) if r["gsis_id"] and r["gsis_it_id"]]
    roster = {r["gsis_id"]: r["gsis_it_id"] for r in players}
    names = {r["gsis_it_id"]: r["full_name"] for r in players}
    plays = {}
    for r in rows(args.plays):
        if (r["season_type"] == "REG" and r["play_type"] == "pass" and r["sack"] == "1" and
                r["two_point_attempt"] != "1" and r["penalty"] != "1" and r["fumble"] != "1" and r["yards_gained"]):
            plays[r["old_game_id"], r["play_id"]] = dict(qid=roster.get(r["passer_player_id"]),
                qb=r["passer_player_name"], loss=-int(float(r["yards_gained"])), rush=[], credited=[],
                shotgun=r["shotgun"] == "1", yardline=100-int(float(r["yardline_100"])))
    for r in rows(args.tracking/"scouting.csv.gz"):
        p = plays.get((r["gameId"], r["playId"]))
        if p and r["pff_role"] == "Pass Rush":
            p["rush"].append(r["nflId"])
            if r["pff_sack"] in ("1", "1.0"):
                p["credited"].append(r["nflId"])
    out = []
    for path in sorted(args.tracking.glob("tracking_*.csv.gz")):
        game = path.name.removeprefix("tracking_").split(".")[0]
        with gzip.open(path, "rt", newline="") as f:
            reader = csv.reader(f)
            idx = {k:i for i,k in enumerate(next(reader))}
            for pid, play_rows in groupby(reader, key=lambda r:r[idx["playId"]]):
                p = plays.get((game, pid))
                if not p or not p["qid"] or not p["rush"]:
                    continue
                frames, events = defaultdict(dict), {}
                for r in play_rows:
                    frame = int(r[idx["frameId"]])
                    events.setdefault(r[idx["event"]], frame)
                    frames[frame][r[idx["nflId"]]] = (float(r[idx["x"]]), float(r[idx["y"]]))
                    sign = 1 if r[idx["playDirection"]] == "right" else -1
                start = events.get("ball_snap", events.get("autoevent_ballsnap"))
                end = events.get("qb_sack", events.get("qb_strip_sack"))
                if start is None or end is None or "NA" not in frames[start]:
                    continue
                line = frames[start]["NA"][0]
                q = p["qid"]
                if any(q not in frames[i] for i in range(start, end+1)):
                    continue
                depth = {i: sign*(line-frames[i][q][0]) for i in range(start,end+1)}
                near = [(i, min((math.dist(frames[i][q],frames[i][r]),r) for r in p["rush"] if r in frames[i]))
                        for i in range(start, end+1) if any(r in frames[i] for r in p["rush"])]
                first = next(((i,r) for i,(gap,r) in near if gap <= 2.5), None)
                if not first:
                    continue
                i, rid = first
                prior_peak = max(depth[j] for j in range(start,i+1))
                out.append(dict(game=game, play=pid, qb=p["qb"], shotgun=p["shotgun"], credited=rid in p["credited"],
                    firstRusher=names.get(rid,rid), finishers=[names.get(r,r) for r in p["credited"]],
                    field=p["yardline"], loss=p["loss"], at=(i-start)/10, stop=(end-start)/10, initial=round(depth[start],2),
                    pressure=round(depth[i],2), deepestBefore=round(prior_peak,2), peak=round(max(depth.values()),2),
                    finish=round(depth[end],2), after=round(depth[end]-depth[i],2)))
    print(json.dumps(out))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tracking", type=Path)
    parser.add_argument("plays", type=Path)
    parser.add_argument("roster", type=Path)
    run(parser.parse_args())
