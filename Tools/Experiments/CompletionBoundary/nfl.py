import collections
import csv
import gzip
import json
import sys

rows = collections.defaultdict(collections.Counter)
for file in sys.argv[1:]:
    with gzip.open(file, "rt", newline="") as handle:
        for play in csv.DictReader(handle):
            def yes(col):
                return play.get(col) in ("1", "1.0")
            if (play["season_type"] != "REG" or play["play_type"] != "pass" or not yes("complete_pass")
                    or yes("touchdown") or yes("fumble") or play["air_yards"] in ("", "NA")):
                continue
            air = int(float(play["air_yards"]))
            key = "negative" if air < 0 else "0–9" if air < 10 else "10–19" if air < 20 else "20–29" if air < 30 else "30+"
            line = rows[key]
            line["catches"] += 1
            out = yes("out_of_bounds")
            assisted = yes("assist_tackle") or yes("tackle_with_assist")
            tackled = yes("solo_tackle") or assisted
            line["exits"] += out
            line["tackles"] += tackled
            line["creditedExits"] += out and tackled
            line["assistedExits"] += out and tackled and assisted
print(json.dumps(rows, sort_keys=True))
