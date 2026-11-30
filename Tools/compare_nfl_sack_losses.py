"""Compare official NFL sack losses with the game's featured-play audit."""
import argparse
import csv
import gzip
import io
import json
from pathlib import Path
import urllib.request

from audit_simulation import sack_loss_distribution

YEARS = range(2021, 2026)
RELEASE = "https://github.com/nflverse/nflverse-data/releases/download/pbp"


def regular_season_losses(stream, year):
    losses = []
    with gzip.GzipFile(fileobj=stream) as compressed, io.TextIOWrapper(compressed, encoding="utf-8-sig") as text:
        for play in csv.DictReader(text):
            if play["season_type"] != "REG" or play["play_type"] != "pass":
                continue
            if float(play["sack"] or 0) != 1 or any(float(play[k] or 0) == 1 for k in ("two_point_attempt", "fumble", "penalty")):
                continue
            if int(play["season"]) != year:
                raise ValueError(f"Unexpected season in play {play['game_id']}, {play['play_id']}")
            if play["yards_gained"] != "":
                losses.append(-int(float(play["yards_gained"])))
    return losses


def benchmark(directory=None):
    all_losses = []
    seasons = {}
    for year in YEARS:
        name = f"play_by_play_{year}.csv.gz"
        source = (directory / name).open("rb") if directory else urllib.request.urlopen(f"{RELEASE}/{name}", timeout=90)
        with source:
            losses = regular_season_losses(source, year)
        if not losses:
            raise ValueError(f"No qualifying sacks in {year}")
        seasons[year] = sack_loss_distribution(losses)
        all_losses.extend(losses)
    return {"regular_season": seasons, "all_five_seasons": sack_loss_distribution(all_losses)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, help="Read downloaded nflverse play_by_play_YYYY.csv.gz files here")
    args = parser.parse_args()
    print(json.dumps(benchmark(args.data_dir), indent=2))
