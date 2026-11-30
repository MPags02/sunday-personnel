"""Compare rusher paths and assigned blockers on the NFL pass-rush tracking sample."""
import argparse
import csv
import gzip
import math
from collections import defaultdict
from itertools import groupby
from pathlib import Path


def records(path):
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", encoding="utf-8-sig", newline="") as file:
        yield from csv.DictReader(file)


def collect_plays(args):
    games = {r["gameId"] for r in records(args.tracking / "games.csv.gz")}
    roster = {r["gsis_id"]: r["gsis_it_id"] for r in records(args.roster)}
    plays = {}
    for r in records(args.plays):
        passer = roster.get(r["passer_player_id"])
        if (passer and r["old_game_id"] in games and r["season_type"] == "REG" and r["qb_dropback"] == "1"
                and r["play_type"] != "no_play" and r["two_point_attempt"] != "1"
                and r["qb_spike"] != "1" and r["qb_scramble"] != "1"):
            plays[r["old_game_id"], r["play_id"]] = dict(qb=passer, sack=r["sack"] == "1", rush=set(),
                                                        graded=set(), blocks=defaultdict(set), blockers=set())
    for r in records(args.tracking / "scouting.csv.gz"):
        play = plays.get((r["gameId"], r["playId"]))
        if play is None:
            continue
        if r["pff_role"] == "Pass Rush":
            play["rush"].add(r["nflId"])
            if any(r.get(field) in ("1", "1.0", "TRUE") for field in ("pff_hit", "pff_hurry", "pff_sack")):
                play["graded"].add(r["nflId"])
        if r["pff_role"] == "Pass Block":
            player = r["pff_nflIdBlockedPlayer"].split(".")[0]
            if player not in ("", "NA"):
                play["blocks"][player].add(r["nflId"])
            play["blockers"].add(r["nflId"])
    return plays


def blocks_line(passer, rusher, blockers):
    dx, dy = passer[0] - rusher[0], passer[1] - rusher[1]
    length = math.hypot(dx, dy)
    if not blockers or length == 0:
        return None
    for x, y in blockers:
        sx, sy = x - rusher[0], y - rusher[1]
        ahead = (sx * dx + sy * dy) / length
        sideways = abs(sx * dy - sy * dx) / length
        if -0.10 <= ahead <= length + 0.25 and sideways <= 0.85:
            return True
    return False


def play_approach(play, frames, idx, radius):
    positions, events, orientation = defaultdict(dict), {}, {}
    for row in frames:
        player, frame = row[idx["nflId"]], int(row[idx["frameId"]])
        events.setdefault(row[idx["event"]], frame)
        if player == play["qb"] or player in play["rush"] or player in play["blockers"]:
            positions[player][frame] = float(row[idx["x"]]), float(row[idx["y"]])
        if player == play["qb"] and row[idx["o"]] not in ("NA", ""):
            orientation[frame] = float(row[idx["o"]])
    snap = events.get("ball_snap", events.get("autoevent_ballsnap"))
    ends = [events[e] for e in ("pass_forward", "qb_sack", "qb_strip_sack") if e in events]
    if snap is None or not ends:
        return None
    end = min(ends)
    quarterback = positions[play["qb"]]
    if end not in quarterback:
        return None
    for frame in range(snap, end + 1):
        if frame not in quarterback:
            continue
        near = sorted((math.dist(quarterback[frame], positions[r][frame]), r)
                      for r in play["rush"] if frame in positions[r])
        if not near or near[0][0] > radius or near[0][1] not in play["graded"]:
            continue
        if not 13 <= frame - snap <= 25:
            return None
        rusher_id = near[0][1]
        rusher = positions[rusher_id]
        assignments = play["blocks"].get(rusher_id, set())
        result = dict(sack=play["sack"], after=(end-frame)/10, offsets={})
        for offset in (2, 3, 4, 5, 6, 7):
            before = frame - offset
            if before not in quarterback or before not in rusher:
                continue
            qx, qy = quarterback[before]
            rx, ry = rusher[before]
            distance = math.hypot(qx-rx, qy-ry)
            if offset == 4 and before in orientation and 2 <= distance <= 6:
                direction = math.degrees(math.atan2(rx-qx, ry-qy))
                result["angle"] = abs((direction-orientation[before]+180) % 360-180)
            blockers = [positions[b][before] for b in assignments if before in positions[b]]
            if not blockers or before-1 not in quarterback or before-1 not in rusher:
                continue
            prior = [positions[b][before-1] for b in assignments if before-1 in positions[b]]
            clear = (blocks_line((qx,qy), (rx,ry), blockers) is False
                     and blocks_line(quarterback[before-1], rusher[before-1], prior) is False)
            closing = (before-2 in rusher and before-2 in quarterback
                       and math.dist(rusher[before-2], quarterback[before-2]) - distance > 0.25)
            result["offsets"][offset] = (min(math.dist(b, (rx,ry)) for b in blockers), clear and closing)
        return result
    return None


def run(args):
    plays = collect_plays(args)
    samples = []
    for path in sorted(args.tracking.glob("tracking_*.csv.gz")):
        game_id = path.name.removeprefix("tracking_").split(".")[0]
        with gzip.open(path, "rt", newline="") as file:
            reader = csv.reader(file)
            idx = {name:i for i,name in enumerate(next(reader))}
            for play_id, frames in groupby(reader,key=lambda r:r[idx["playId"]]):
                play = plays.get((game_id, play_id))
                if play and play["graded"] and (sample := play_approach(play, frames, idx, args.radius)):
                    samples.append(sample)
    if args.radius == 2:
        for name,low,high in (("front",-1,60),("side",60,120),("behind",120,180)):
            group = [s for s in samples if "angle" in s and low < s["angle"] <= high]
            print(name, len(group), sum(s["sack"] for s in group),
                  sum(not s["sack"] and s["after"] <= .3 for s in group))
    else:
        for offset in (2, 3, 4, 5, 6, 7):
            group = [s for s in samples if offset in s["offsets"]]
            clear = [s for s in group if s["offsets"][offset][1]]
            print(offset, len(group), "near assigned blocker", sum(s["offsets"][offset][0] <= 1.5 for s in group),
                  "clear and closing",len(clear), "clear but near",sum(s["offsets"][offset][0] <= 1.5 for s in clear),
                  "clear sacks",sum(s["sack"] for s in clear), "all sacks",sum(s["sack"] for s in group))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("radius", choices=[2.0,2.5], type=float)
    parser.add_argument("tracking", type=Path)
    parser.add_argument("plays", type=Path)
    parser.add_argument("roster", type=Path)
    run(parser.parse_args())
