"""Classify the possession, opponent credited with stopping it, and end-zone decision on clean NFL picks."""
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
import re
import sys

catch = re.compile(r"INTERCEPTED by .*? at (?:(?P<club>[A-Z]{2,3}) (?P<yard>-?\d+)|(?P<fifty>50))\b")

def study(folder):
    slots = {}
    for f in folder.glob("roster_202[1-5].csv"):
        with f.open(encoding="utf-8-sig") as data:
            for row in csv.DictReader(data):
                slots[row["season"], row["gsis_id"]] = row["depth_chart_position"] or row["position"]
    results = defaultdict(Counter)
    examples = {}
    for f in sorted(folder.glob("play_by_play_202[1-5].csv.gz")):
        with gzip.open(f, "rt", encoding="utf-8-sig", newline="") as data:
            for row in csv.DictReader(data):
                if row["season_type"] != "REG" or row["interception"] != "1" or row["two_point_attempt"] == "1":
                    continue
                if row["penalty"] == "1" or "PENALTY" in row["desc"].upper() or row["fumble"] == "1" or row["lateral_return"] == "1" or row["lateral_interception_player_id"]:
                    continue
                final = row["desc"].split("was REVERSED.")[-1]
                matches = list(catch.finditer(final))
                m = matches[-1] if matches else None
                if not m or not row["return_yards"] or not row["interception_player_id"]:
                    continue
                own = 50 if m["fifty"] else int(m["yard"])
                if not m["fifty"] and m["club"] != row["defteam"]:
                    if m["club"] != row["posteam"]:
                        continue
                    own = 100 - own
                if own >= 100:
                    continue
                gain = int(row["return_yards"])
                td = row["return_touchdown"] == "1"
                tb = own <= 0 and ("touchback" in final.lower() if "was REVERSED." in row["desc"] else row["touchback"] == "1" or "Touchback" in final)
                role = slots.get((row["season"], row["interception_player_id"]), "?")
                defenders = set()
                for prefix, n in (("solo_tackle", 2), ("tackle_with_assist", 2), ("assist_tackle", 4)):
                    for i in range(1,n+1):
                        if row[f"{prefix}_{i}_team"] == row["posteam"] and row[f"{prefix}_{i}_player_id"]:
                            defenders.add(row[f"{prefix}_{i}_player_id"])
                target = row["receiver_player_id"]
                named = "target joined tackle" if target and target in defenders else "other named pursuer" if defenders else "no credited offensive tackler"
                zone = "field" if own > 0 else "end zone"
                result = "touchback" if tb else "score" if td else "0" if gain == 0 else "negative" if gain < 0 else "1–6" if gain <= 6 else "7–13" if gain <= 13 else "14–19" if gain <= 19 else "20+"
                air = int(float(row["air_yards"])) if row["air_yards"] else None
                depth = "unknown" if air is None else "behind line" if air < 0 else "0–9" if air < 10 else "10–19" if air < 20 else "20+"
                for key in (zone, f"{zone} / {depth} air", f"{zone} / {named}", f"{zone} / {role}", f"{zone} / {depth} air / {role}"):
                    results[key][result] += 1
                if zone == "end zone":
                    results[f"end zone / {'goal line' if own == 0 else '1–4 deep' if own >= -4 else '5+ deep'}"][result] += 1
                    if row["qtr"] in ("2","4") and float(row["quarter_seconds_remaining"] or 901) <= 60:
                        results["end zone / final minute of half"][result] += 1
                for who in defenders:
                    results[f"{zone} tackler positions"][slots.get((row["season"],who),"?")] += 1
                ex = (zone, named, result)
                if ex not in examples:
                    examples[ex] = dict(game=row["game_id"], play=row["play_id"], fielded=own,
                                        yards=gain, interceptor=row["interception_player_name"], intended=row["receiver_player_name"],
                                        stopper_group=named, description=row["desc"])
    return dict(splits=results, examples=list(examples.values()))

if __name__ == "__main__":
    print(json.dumps(study(Path(sys.argv[1])), indent=2))
