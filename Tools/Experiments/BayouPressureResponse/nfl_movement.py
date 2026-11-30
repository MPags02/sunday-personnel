"""Summarize physical throws following a two-yard approach by a charted NFL pass rusher."""
import argparse
import csv
import gzip
from collections import Counter, defaultdict
from itertools import groupby
from math import dist
from pathlib import Path


def rows(path):
    open_file = gzip.open if path.suffix == ".gz" else open
    with open_file(path, "rt", encoding="utf-8-sig", newline="") as file:
        yield from csv.DictReader(file)


def indexed_plays(track_dir, play_file, roster_file):
    games = {row["gameId"] for row in rows(track_dir / "games.csv.gz")}
    roster = {row["gsis_id"]: row["gsis_it_id"] for row in rows(roster_file)}
    plays = {}
    for row in rows(play_file):
        game = row["old_game_id"]
        passer = roster.get(row["passer_player_id"])
        if (game in games and passer and row["season_type"] == "REG" and row["qb_dropback"] == "1"
                and row["play_type"] != "no_play" and row["qb_spike"] != "1"
                and row["two_point_attempt"] != "1" and row["qb_scramble"] != "1"):
            plays[game, row["play_id"]] = dict(passer=passer, name=row["passer_player_name"],
                                               sack=row["sack"] == "1", rush=set(), graded=set())
    for row in rows(track_dir / "scouting.csv.gz"):
        play = plays.get((row["gameId"], row["playId"]))
        if play is None or row["pff_role"] != "Pass Rush":
            continue
        play["rush"].add(row["nflId"])
        if any(row.get(field) in ("1", "1.0", "TRUE") for field in ("pff_hit", "pff_sack", "pff_hurry")):
            play["graded"].add(row["nflId"])
    return plays


def first_approach(play, frames, index):
    locations = defaultdict(dict)
    events = {}
    for row in frames:
        frame = int(row[index["frameId"]])
        events.setdefault(row[index["event"]], frame)
        direction = 1 if row[index["playDirection"]] == "right" else -1
        player = row[index["nflId"]]
        if player == play["passer"] or player in play["rush"]:
            locations[player][frame] = float(row[index["x"]]), float(row[index["y"]])
    snap = events.get("ball_snap", events.get("autoevent_ballsnap"))
    stops = [events[name] for name in ("qb_sack", "qb_strip_sack", "pass_forward") if name in events]
    if snap is None or not stops:
        return None
    end = min(stops)
    passer = locations[play["passer"]]
    if end not in passer:
        return None
    for frame in range(snap, end + 1):
        if frame not in passer:
            continue
        near = sorted((dist(passer[frame], locations[player][frame]), player)
                      for player in play["rush"] if frame in locations[player])
        if not near or near[0][0] > 2 or near[0][1] not in play["graded"]:
            continue
        return dict(name=play["name"], sack=play["sack"], elapsed=(frame - snap) / 10,
                    remaining=(end - frame) / 10, movement=dist(passer[frame], passer[end]),
                    forward=(passer[end][0] - passer[frame][0]) * direction,
                    sideways=abs(passer[end][1] - passer[frame][1]),
                    other=near[1][0] if len(near) > 1 else float("inf"))
    return None


def summary(args):
    plays = indexed_plays(args.tracking, args.plays, args.roster)
    observations = []
    for path in sorted(args.tracking.glob("tracking_*.csv.gz")):
        game = path.name.removeprefix("tracking_").split(".")[0]
        with gzip.open(path, "rt", newline="") as file:
            source = csv.reader(file)
            index = {name: i for i, name in enumerate(next(source))}
            for key, frames in groupby(source, key=lambda row: row[index["playId"]]):
                play = plays.get((game, key))
                if play and play["graded"] and (sample := first_approach(play, frames, index)):
                    observations.append(sample)
    quick = [play for play in observations if play["elapsed"] <= 2.5]
    for label, group in [("All observed approaches", observations), ("Quick approaches", quick),
                         ("Quick with another rusher within 3 yards", [p for p in quick if p["other"] <= 3]),
                         ("Quick with more room", [p for p in quick if p["other"] > 3])]:
        moving_throws = sum(not p["sack"] and p["remaining"] >= 0.3 and p["movement"] >= 1 for p in group)
        print(label, len(group), "sacks", sum(p["sack"] for p in group), "moving throws", moving_throws)
    steps = [p for p in quick if not p["sack"] and 0.3 <= p["remaining"] <= 1.2
             and 0.75 <= p["forward"] <= 2.5 and p["sideways"] < 2]
    print("Short forward steps", len(steps), dict(Counter(p["name"] for p in steps)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tracking", type=Path, help="tracking_<game id>.csv.gz, games.csv.gz and scouting.csv.gz")
    parser.add_argument("plays", type=Path, help="2021 play-by-play CSV or gzip")
    parser.add_argument("roster", type=Path, help="2021 roster CSV with gsis_it_id")
    summary(parser.parse_args())
