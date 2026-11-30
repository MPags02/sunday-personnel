"""Join one nflverse play-by-play CSV.GZ to its personnel file. Requires Python and duckdb."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
import re

import duckdb


def positions(label):
    return Counter({position: int(count) for count, position in re.findall(r"(\d+)\s+([A-Z]+)", label or "")})


def eligible(path):
    with gzip.open(path, "rt", encoding="utf-8") as stream:
        return {
            (row["game_id"], int(row["play_id"])): row["defteam"]
            for row in csv.DictReader(stream)
            if row["season_type"] == "REG" and row["qtr"] in {"1", "2", "3", "4"}
            and row["play_type"] in {"pass", "run"}
            and all(row[key] != "1" for key in ("qb_kneel", "qb_spike", "two_point_attempt"))
        }


def counts(play_by_play, participation):
    plays = eligible(play_by_play)
    reader = duckdb.read_parquet if participation.suffix == ".parquet" else duckdb.read_csv
    rows = reader(str(participation)).project("nflverse_game_id, play_id, defense_personnel, offense_personnel").fetchall()
    groups = defaultdict(lambda: defaultdict(Counter))
    seen = set()
    missing = Counter()
    for game, play, defense_label, offense_label in rows:
        key = (game, play)
        if key not in plays:
            continue
        if key in seen:
            raise ValueError(f"Duplicated participation record for {key}")
        seen.add(key)
        defense = positions(defense_label)
        db = sum(defense[p] for p in ("DB", "CB", "S", "SAF", "SS", "FS", "NB"))
        if sum(defense.values()) != 11 or db == 0:
            missing["unclassified_defense"] += 1
            continue
        offense = positions(offense_label)
        alignment = (offense["RB"] + offense["FB"], offense["TE"], offense["WR"])
        family = {(1, 1, 3): "11", (1, 2, 2): "12"}.get(alignment, "other")
        bucket = "sixOrMore" if db >= 6 else "five" if db == 5 else "fourOrFewer"
        for group in ("all", family):
            for label in ("league", plays[key]):
                groups[group][label]["snaps"] += 1
                groups[group][label][bucket] += 1
    missing["no_participation_record"] = len(set(plays) - seen)
    return {"eligible": len(plays), "missing": missing, "groups": groups}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("play_by_play", type=Path)
    parser.add_argument("participation", type=Path)
    args = parser.parse_args()
    print(json.dumps(counts(args.play_by_play, args.participation), sort_keys=True, indent=2))
