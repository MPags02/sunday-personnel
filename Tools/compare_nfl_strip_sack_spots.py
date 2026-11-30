"""Measure strip-sack and recovery spots explicitly named in NFL regular-season play descriptions."""
import argparse
from collections import Counter
import csv
import gzip
import io
import json
from pathlib import Path
import re
import urllib.request

from compare_nfl_contact_fumbles import RELEASE, flagged, named, opportunity

SPOT = r"(?:(?P<team>[A-Z]{2,3}) (?P<yard>\d{1,2})\b|(?P<midfield>50)\b)"
SACK = re.compile(r"\bsacked at " + SPOT, re.I)
RECOVERY = re.compile(r"\b(?:recovered by [^,;]{1,65}? at |(?:and )?recovers at )" + SPOT, re.I)
TEAM = {"LA": "LAR", "JAC": "JAX", "WSH": "WAS"}


def spot(match, offense, defense):
    if match.group("midfield"):
        return 50
    name = match.group("team").upper()
    line = int(match.group("yard"))
    if not 0 < line < 50:
        return None
    sides = [TEAM.get(t, t) for t in (offense, defense)]
    name = TEAM.get(name, name)
    if name in sides:
        return line if name == sides[0] else 100 - line
    return None


def chart(play):
    result = opportunity(play)
    if not result or result[0] != "sack" or not flagged(play, "fumble"):
        return None
    if play["fumbled_1_player_id"] != result[1] or play["fumbled_1_team"] != play["posteam"] or named(play["fumbled_2_player_id"]):
        return None
    text = play["desc"]
    if "reversed" in text.lower() or len(SACK.findall(text)) != 1:
        return None
    loose = SACK.search(text)
    recovered = RECOVERY.search(text, loose.end())
    if not recovered or not named(play["fumble_recovery_1_team"]) or not named(play["fumble_recovery_1_player_id"]):
        return None
    marks = [spot(m, play["posteam"], play["defteam"]) for m in (loose, recovered)]
    if None in marks:
        return None
    return marks[1] - marks[0]


def benchmark(directory=None):
    combined = Counter()
    seasons = {}
    for year in range(2021, 2026):
        filename = f"play_by_play_{year}.csv.gz"
        stream = (directory / filename).open("rb") if directory else urllib.request.urlopen(f"{RELEASE}/{filename}", timeout=90)
        counts = Counter()
        with stream, gzip.GzipFile(fileobj=stream) as gz, io.TextIOWrapper(gz, encoding="utf-8-sig") as text:
            for play in csv.DictReader(text):
                movement = chart(play)
                if movement is not None:
                    counts[movement] += 1
        if not counts:
            raise ValueError(f"No matched strip and recovery spots in {year}")
        seasons[year] = dict(sorted(counts.items()))
        combined.update(counts)
    return {"annual_signed_yards_toward_opponents_goal": seasons,
            "combined_signed_yards_toward_opponents_goal": dict(sorted(combined.items()))}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, help="Read local nflverse play_by_play_YYYY.csv.gz files")
    print(json.dumps(benchmark(parser.parse_args().data_dir), indent=2))
