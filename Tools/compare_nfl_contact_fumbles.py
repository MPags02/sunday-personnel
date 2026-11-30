"""Benchmark first fumbles by the ball carrier on NFL regular-season scrimmage plays."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import io
import json
from pathlib import Path
import urllib.request

RELEASE = "https://github.com/nflverse/nflverse-data/releases/download/pbp"


def flagged(play, field):
    return play.get(field) in ("1", "1.0")


def named(value):
    return value not in (None, "", "NA")


def opportunity(play):
    if play["season_type"] != "REG" or play["play_type"] not in ("pass", "run"):
        return None
    if any(flagged(play, flag) for flag in ("two_point_attempt", "penalty", "lateral_reception", "lateral_rush", "qb_kneel")):
        return None
    for flag, group, player in (("complete_pass", "catch", "receiver_player_id"),
                                ("sack", "sack", "passer_player_id"),
                                ("qb_scramble", "scramble", "rusher_player_id"),
                                ("rush_attempt", "designed_run", "rusher_player_id")):
        if flagged(play, flag) and named(play.get(player)):
            return group, play[player]
    return None


def record(plays, year):
    cohorts = defaultdict(Counter)
    for play in plays:
        result = opportunity(play)
        if result is None:
            continue
        if int(play["season"]) != year:
            raise ValueError(f"Unexpected season for {play['game_id']} play {play['play_id']}")
        group, carrier = result
        line = cohorts[group]
        line["opportunities"] += 1
        if not flagged(play, "fumble") or play["fumbled_1_player_id"] != carrier or play["fumbled_1_team"] != play["posteam"]:
            continue
        line["fumbles"] += 1
        recovery = play.get("fumble_recovery_1_team")
        if named(recovery):
            line["own_recovery" if recovery == play["posteam"] else "opponent_recovery"] += 1
        else:
            line["recovery_team_unrecorded"] += 1
        forcer = play.get("forced_fumble_player_1_player_id")
        if named(forcer):
            line["named_force"] += 1
        recoverer = play.get("fumble_recovery_1_player_id")
        if named(recoverer) and named(recovery):
            if recovery == play["posteam"]:
                line["fumbler_recovers" if recoverer == carrier else "teammate_recovers"] += 1
            elif named(forcer):
                line["forcer_recovers" if recoverer == forcer else "other_defender_recovers"] += 1
    if set(cohorts) != {"catch", "sack", "scramble", "designed_run"}:
        raise ValueError(f"Missing play category for {year}")
    return cohorts


def benchmark(directory=None):
    seasons, combined = {}, defaultdict(Counter)
    for year in range(2021, 2026):
        name = f"play_by_play_{year}.csv.gz"
        source = (directory / name).open("rb") if directory else urllib.request.urlopen(f"{RELEASE}/{name}", timeout=90)
        with source, gzip.GzipFile(fileobj=source) as gz, io.TextIOWrapper(gz, encoding="utf-8-sig") as data:
            seasons[year] = record(csv.DictReader(data), year)
        for group, line in seasons[year].items():
            combined[group].update(line)
    return {"regular_season": seasons, "combined": combined}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, help="Directory containing nflverse play_by_play_YYYY.csv.gz files")
    args = parser.parse_args()
    print(json.dumps(benchmark(args.data_dir), indent=2, sort_keys=True))
