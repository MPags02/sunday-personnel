"""Fourth-down scrimmage holds by result and offender position in public NFL regular-season records."""

import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
import re

HOLD = re.compile(
    r"penalty on ([A-Z]+)-(?:\d+-)?([\w.' -]+), offensive holding, (declined|\d+ yards?)",
    re.I,
)


def norm(name):
    return re.sub(r"[^a-z]", "", name.lower())


def original_result(play, description):
    if "TOUCHDOWN" in description.upper():
        return "converted"
    if "pass incomplete" in description.lower():
        return "stopped"
    gains = re.findall(r"\bfor (-?\d+) yards?\b", description, re.I)
    if gains:
        return "converted" if int(gains[-1]) >= int(play["ydstogo"]) else "stopped"
    if "no gain" in description.lower():
        return "stopped"
    return "unclassified"


def study(root):
    by_name, by_id = defaultdict(set), {}
    for path in root.glob("roster_202*.csv"):
        for p in csv.DictReader(path.open(encoding="utf-8-sig")):
            year = int(p["season"])
            if not p["gsis_id"]:
                continue
            by_id[year, p["gsis_id"]] = (
                p["position"],
                p["depth_chart_position"] or p["position"],
            )
            for first in [p["first_name"], p["football_name"]]:
                if first and p["last_name"]:
                    by_name[year, p["team"], norm(first[0] + p["last_name"])].add(
                        p["gsis_id"]
                    )
    counts, positions, roster_roles, samples = Counter(), Counter(), Counter(), []
    for path in sorted(root.glob("play_by_play_202*.csv.gz")):
        with gzip.open(path, "rt", encoding="utf-8-sig", newline="") as data:
            for p in csv.DictReader(data):
                year, text = int(p["season"]), p["desc"]
                if (
                    not 2021 <= year <= 2025
                    or p["season_type"] != "REG"
                    or p["down"] != "4"
                ):
                    continue
                flag = HOLD.search(text)
                if (
                    not flag
                    or flag[1].upper() != p["posteam"]
                    or len(re.findall(r"penalty on ", text, re.I)) != 1
                ):
                    continue
                if re.search(r"punt|field goal|extra point|offset", text, re.I):
                    continue
                decision = "declined" if flag[3].lower() == "declined" else "accepted"
                result = original_result(p, text[: flag.start()])
                if p["fourth_down_failed"] == "1" and decision == "declined":
                    assert result != "converted"
                    result = "stopped"
                id = p["penalty_player_id"] if decision == "accepted" else None
                if not id:
                    candidates = by_name[year, p["posteam"], norm(flag[2])]
                    if len(candidates) == 1:
                        id = next(iter(candidates))
                position, role = by_id.get((year, id), ("unknown", "unknown"))
                counts[f"{result} / {decision}"] += 1
                positions[position] += 1
                roster_roles[role] += 1
                samples.append(
                    {
                        "game": p["game_id"],
                        "play": int(p["play_id"]),
                        "quarter": p["qtr"],
                        "time": p["time"],
                        "offense": p["posteam"],
                        "defense": p["defteam"],
                        "to_go": int(p["ydstogo"]),
                        "flagged": flag[2],
                        "position": position,
                        "roster_role": role,
                        "result": result,
                        "decision": decision,
                    }
                )
    return {
        "counts": counts,
        "positions": positions,
        "roster_roles": roster_roles,
        "plays": samples,
    }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("csv_folder", type=Path)
    print(json.dumps(study(cli.parse_args().csv_folder), ensure_ascii=False, indent=2))
