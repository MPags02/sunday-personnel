import collections
import csv
import gzip
import json
import sys

rows = collections.defaultdict(collections.Counter)
histograms = collections.defaultdict(collections.Counter)

def record(key, yards):
    rows[key]["catches"] += 1
    rows[key]["yac"] += yards
    histograms[key][yards] += 1

for source in sys.argv[1:]:
    with gzip.open(source, "rt", newline="") as handle:
        for play in csv.DictReader(handle):
            def yes(key):
                return play.get(key) in ("1", "1.0")
            if (play["season_type"] != "REG" or play["play_type"] != "pass" or not yes("complete_pass")
                    or yes("touchdown") or yes("fumble") or yes("two_point_attempt")):
                continue
            try:
                air, yac, goal = (int(float(play[key])) for key in ("air_yards", "yards_after_catch", "yardline_100"))
            except ValueError:
                continue
            band = "behind line" if air < 0 else "0–9" if air < 10 else "10–19" if air < 20 else "20–29" if air < 30 else "30+"
            record(band + " all", yac)
            if not any(yes(key) for key in ("solo_tackle", "assist_tackle", "tackle_with_assist")):
                continue
            record(band + " tackled", yac)
            record(band + (" tackled out" if yes("out_of_bounds") else " tackled in"), yac)
            if goal - air >= 10:
                record(band + " tackled with room", yac)

print(json.dumps({"categories": {key: {**data, "yacCounts": histograms[key]} for key, data in rows.items()}}, sort_keys=True))
