import collections
import concurrent.futures
import csv
import gzip
import hashlib
import io
import json
import urllib.request

ROOT = "https://github.com/nflverse/nflverse-data/releases/download/pbp"
SCRIMMAGE = {"pass", "run", "qb_kneel", "qb_spike"}
MISSING = {"", "NA", "NaN"}
BANDS = ((5, "1–5"), (10, "6–10"), (20, "11–20"), (35, "21–35"))

def measure(year):
    with urllib.request.urlopen(f"{ROOT}/play_by_play_{year}.csv.gz", timeout=35) as body:
        compressed = body.read()
    drives = {}
    games = set()
    passing = collections.defaultdict(collections.Counter)
    with gzip.GzipFile(fileobj=io.BytesIO(compressed)) as decompressed:
        for p in csv.DictReader(io.TextIOWrapper(decompressed, encoding="utf-8")):
            if p["season_type"] != "REG":
                continue
            games.add(p["game_id"])
            club, drive, yards = p["posteam"], p["fixed_drive"], p["yardline_100"]
            if any(x in MISSING for x in (club,drive,yards)):
                continue
            kind = p["play_type"]
            scrimmage = kind in SCRIMMAGE
            penalty = kind == "no_play" and p["penalty"] == "1"
            if p["two_point_attempt"] == "1" or not (scrimmage or penalty or kind in {"punt", "field_goal"}):
                continue
            on_drive = drives.setdefault((p["game_id"], drive, club), [False, False, None])
            y = int(float(yards))
            on_drive[0] |= y <= 20
            on_drive[1] |= y <= 20 and scrimmage
            if not scrimmage:
                continue
            touchdown = p["touchdown"] == "1" and p["td_team"] == club
            if touchdown:
                if p["pass_touchdown"] == "1":
                    on_drive[2] = "completion"
                elif p["qb_scramble"] == "1":
                    on_drive[2] = "scramble"
                elif p["rush_touchdown"] == "1":
                    on_drive[2] = "run"
                else:
                    on_drive[2] = "other"
            if y > 35 or p["qb_dropback"] != "1":
                continue
            band = next(label for last,label in BANDS if y <= last)
            stats = passing[band]
            stats["dropbacks"] += 1
            stats["sacks"] += p["sack"] == "1"
            stats["interceptions"] += p["interception"] == "1"
            stats["scores"] += touchdown
            stats["passingTD"] += touchdown and p["pass_touchdown"] == "1"
            if p["air_yards"] not in MISSING and p["pass_attempt"] == "1":
                stats["throwsAtTarget"] += 1
                endpoint = float(p["air_yards"]) >= y
                stats["endZoneTargets"] += endpoint
                stats["endZoneInterceptions"] += endpoint and p["interception"] == "1"
                stats["endZoneCompletions"] += endpoint and p["complete_pass"] == "1"
                stats["completions"] += p["complete_pass"] == "1"
    assert len(games) == (271 if year == 2022 else 272), (year,len(games))
    return year, {
        "sha256": hashlib.sha256(compressed).hexdigest(),
        "games": len(games),
        "possessions": len(drives),
        "reachedRedZone": sum(entered for entered, snapped, td in drives.values()),
        "snappedInRedZone": sum(snapped for entered, snapped, td in drives.values()),
        "touchdownPlays": collections.Counter(td for entered,snapped,td in drives.values() if entered and td),
        "touchdownsAfterRedZoneSnap": sum(bool(snapped and td) for entered,snapped,td in drives.values()),
        "pass": passing,
    }

with concurrent.futures.ThreadPoolExecutor(max_workers=2) as work:
    result = dict(work.map(measure, range(2021, 2025)))
print(json.dumps(result, sort_keys=True))
