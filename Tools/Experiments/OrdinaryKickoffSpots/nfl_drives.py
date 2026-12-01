"""Read ordinary post-kick possessions from an nflverse play_by_play_YEAR.csv.gz file."""
from collections import Counter
import csv
import gzip
import itertools
import json
from pathlib import Path
from statistics import mean
import sys


def number(row, key):
    return float(row[key]) if row.get(key) not in ("", None, "NA") else 0.0


def ordinary_drive(plays):
    kicks = [i for i, p in enumerate(plays) if p["kickoff_attempt"] == "1" and p["play_type"] == "kickoff"]
    if not kicks:
        return
    i = kicks[-1]
    kick = plays[i]
    desc = kick["desc"].lower()
    safety_spot = " from " + kick["defteam"].lower() + " 20 "
    if kick["penalty"] == "1" or any(term in desc for term in ("onside", "free kick", "safety kick", safety_spot)):
        return
    if kick["touchdown"] == "1" or kick["own_kickoff_recovery"] == "1":
        return
    receiver = kick["posteam"]
    snaps = [
        p for p in plays[i + 1:]
        if p["posteam"] == receiver and p["down"] and p["yardline_100"]
        and p["play_type"] not in ("", "kickoff", "extra_point") and p["two_point_attempt"] != "1"
        and (p["play_type"] != "no_play" or p["penalty"] == "1")
    ]
    if not snaps:
        return
    punt = any(p["punt_attempt"] == "1" for p in snaps)
    scrimmage = sum(p["play_type"] in ("pass", "run", "qb_kneel", "qb_spike") for p in snaps)
    if kick["touchback"] == "1":
        kind = "touchback"
    elif kick["kickoff_returner_player_id"]:
        kind = "returned"
    else:
        kind = "other"
    return {
        "game": kick["game_id"],
        "kind": kind,
        "start": int(100 - number(snaps[0], "yardline_100")),
        "td": any(p["touchdown"] == "1" and p["td_team"] == receiver for p in snaps),
        "fg": any(p["field_goal_result"] == "made" for p in snaps),
        "punt": punt,
        "threeAndPunt": punt and scrimmage <= 3,
        "reached20": any(number(p, "yardline_100") <= 20 for p in snaps),
    }


def report(path):
    out = []
    with gzip.open(path, "rt", encoding="utf-8-sig", newline="") as stream:
        season = (r for r in csv.DictReader(stream) if r["season_type"] == "REG")
        for _, game in itertools.groupby(season, lambda r: r["game_id"]):
            for _, drive in itertools.groupby(game, lambda r: r["fixed_drive"]):
                result = ordinary_drive(list(drive))
                if result:
                    out.append(result)
    answer = {"file": path.name, "gameCount": len({r["game"] for r in out})}
    for selection in ("all", "touchback", "returned", "other"):
        rows = [r for r in out if selection == "all" or r["kind"] == selection]
        if rows:
            answer[selection] = {
                "count": len(rows),
                "firstSnap": mean(r["start"] for r in rows),
                **{k: mean(r[k] for r in rows) for k in ("td", "fg", "punt", "threeAndPunt", "reached20")},
                "startingSpots": dict(Counter(r["start"] for r in rows).most_common()),
            }
    return answer


if __name__ == "__main__":
    print(json.dumps([report(Path(p)) for p in sys.argv[1:]], indent=2))

