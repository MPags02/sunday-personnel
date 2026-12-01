"""Export both real rosters and all of Mill Creek's scheduled opponents from seed 96317."""
import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from audit_simulation import read_career

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("opening_save", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
game = read_career(args.opening_save, include_history=False)
assert game["week"] == 1 and game["userClub"] == 23
assert game["clubs"][23]["name"] == "Mill Creek Foundry" and game["clubs"][0]["name"] == "Lake City Herons"
fixtures = [{k: f[k] for k in ("id", "home", "away")} for f in game["schedule"]
            if f["week"] <= 18 and 23 in (f["home"], f["away"]) and 0 not in (f["home"], f["away"])]
args.output.write_text(json.dumps({"clubs": game["clubs"], "schedule": fixtures}), encoding="utf-8")
