"""Count NFL named pass targets and interceptions in the engine study's depth bands."""

import argparse
from collections import Counter
import csv
import gzip
import hashlib
import io
import json
from pathlib import Path
from urllib.request import urlopen

YEARS = range(2021, 2026)
BANDS = ("behind line", "0-9", "10-19", "20+")
SOURCE = "https://github.com/nflverse/nflverse-data/releases/download/pbp/play_by_play_{year}.csv.gz"
YES = {"1", "1.0"}
MISSING = {"", "NA"}


def depth_band(air_yards):
    if air_yards < 0:
        return "behind line"
    if air_yards < 10:
        return "0-9"
    if air_yards < 20:
        return "10-19"
    return "20+"


def count_targets(rows):
    total = Counter()
    games = set()
    bands = {band: Counter(targets=0, interceptions=0) for band in BANDS}
    field_bands = {band: Counter(targets=0, interceptions=0) for band in BANDS}
    for row in rows:
        if row["season_type"] != "REG" or row["play_type"] == "no_play" or row["two_point_attempt"] in YES:
            continue
        if row["pass_attempt"] not in YES or row["sack"] in YES:
            continue
        games.add(row["game_id"])
        interception = row["interception"] in YES
        total["attempts"] += 1
        total["interceptions"] += interception
        if row["receiver_player_id"] in MISSING or row["air_yards"] in MISSING:
            total["interceptionsWithoutNamedTargetAndDepth"] += interception
            continue
        air = float(row["air_yards"])
        band = depth_band(air)
        bands[band].update(targets=1, interceptions=interception)
        if row["yardline_100"] not in MISSING and air < float(row["yardline_100"]):
            field_bands[band].update(targets=1, interceptions=interception)

    assert sum(row["interceptions"] for row in bands.values()) + total["interceptionsWithoutNamedTargetAndDepth"] == total["interceptions"]
    assert sum(row["targets"] for row in bands.values()) <= total["attempts"]
    return {"games": len(games), "totals": total, "byDepth": bands, "byDepthInField": field_bands}


def read_season(year, cache_directory=None):
    url = SOURCE.format(year=year)
    cached = cache_directory / f"play_by_play_{year}.csv.gz" if cache_directory is not None else None
    if cached is not None and cached.is_file():
        compressed = cached.read_bytes()
    else:
        with urlopen(url, timeout=60) as response:
            compressed = response.read()
    with gzip.open(io.BytesIO(compressed), mode="rt", encoding="utf-8", newline="") as source:
        summary = count_targets(csv.DictReader(source))
    assert summary["games"] in (271, 272), f"{year} is missing regular-season games"
    return {
        "year": year,
        "source": url,
        "sourceSHA256": hashlib.sha256(compressed).hexdigest(),
        **summary,
    }


def combine(seasons, dimension):
    combined = {band: Counter() for band in BANDS}
    for season in seasons:
        for band, counts in season[dimension].items():
            combined[band].update(counts)
    return {
        band: {**counts, "interceptionRatePct": round(counts["interceptions"] * 100 / counts["targets"], 3)}
        for band, counts in combined.items()
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--cache-directory", type=Path)
    parser.add_argument("--first-season", type=int, choices=YEARS, default=YEARS.start)
    args = parser.parse_args()
    seasons = [read_season(year, args.cache_directory) for year in range(args.first_season, YEARS.stop)]
    summary = {
        "seasons": seasons,
        "byDepth": combine(seasons, "byDepth"),
        "byDepthInField": combine(seasons, "byDepthInField"),
    }
    args.output.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
