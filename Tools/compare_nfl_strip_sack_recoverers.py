"""Identify first recoverers on NFL strip sacks with known in-field spots."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import io
import json
from pathlib import Path
import urllib.request

from compare_nfl_contact_fumbles import RELEASE, named
from compare_nfl_strip_sack_spots import chart


def recovery(play, movement, roster):
    recoverer = play["fumble_recovery_1_player_id"]
    side = "own" if play["fumble_recovery_1_team"] == play["posteam"] else "opponent"
    position = roster.get(recoverer) or "unknown"
    direction = "forward" if movement > 0 else "backward" if movement < 0 else "same"
    yards = play.get("fumble_recovery_1_yards")
    after = "unknown" if not named(yards) else "moved" if float(yards) != 0 else "zero"
    counts = Counter({side: 1, f"{side}/{position}": 1, f"travel_{direction}": 1})
    if recoverer == play["fumbled_1_player_id"]:
        counts["fumbler_recovers"] += 1
    if recoverer == play.get("forced_fumble_player_1_player_id"):
        counts["forcer_recovers"] += 1
    return after, direction, counts


def stream(directory, filename, url):
    return (directory / filename).open("rb") if directory else urllib.request.urlopen(url + "/" + filename, timeout=90)


def benchmark(directory=None):
    results = defaultdict(lambda: defaultdict(Counter))
    for year in range(2021, 2026):
        roster_url = "https://github.com/nflverse/nflverse-data/releases/download/rosters"
        with stream(directory, f"roster_{year}.csv", roster_url) as raw, io.TextIOWrapper(raw, encoding="utf-8-sig") as text:
            roster = {p["gsis_id"]: p["position"] for p in csv.DictReader(text) if named(p["gsis_id"])}
        with stream(directory, f"play_by_play_{year}.csv.gz", RELEASE) as raw, gzip.GzipFile(fileobj=raw) as gz, io.TextIOWrapper(gz, encoding="utf-8-sig") as text:
            for play in csv.DictReader(text):
                movement = chart(play)
                if movement is None:
                    continue
                after, direction, counts = recovery(play, movement, roster)
                for group in ("all_seasons", "2021–23" if year <= 2023 else "2024–25"):
                    records = results[group]
                    records["all_first_recoveries"].update(counts)
                    records["movement_after_recovery/" + after].update(counts)
                    records["loose_ball_direction/" + direction].update(counts)
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, help="Directory with nflverse play_by_play_YYYY.csv.gz and roster_YYYY.csv files")
    print(json.dumps(benchmark(parser.parse_args().data_dir), indent=2, sort_keys=True))
