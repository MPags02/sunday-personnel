"""Which defensive player entered when a five-DB NFL unit became a six-DB unit?"""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path

CORNERS = {"CB", "NB"}
SAFETIES = {"S", "SAF", "FS", "SS"}
BACKS = CORNERS | SAFETIES | {"DB"}
LINEBACKERS = {"LB", "ILB", "OLB", "MLB"}
LINEMEN = {"DL", "DT", "DE", "NT"}

def role(position):
    if position in CORNERS:
        return "corner"
    if position in SAFETIES:
        return "safety"
    if position in LINEBACKERS:
        return "linebacker"
    if position in LINEMEN:
        return "defensiveLine"
    return position

def observe(pbp, participation):
    units = {}
    with participation.open(encoding="utf8", newline="") as file:
        for row in csv.DictReader(file):
            ids = (row["defense_players"] or "").split(";")
            positions = (row["defense_positions"] or "").split(";")
            if len(ids) != 11 or len(positions) != 11 or len(set(ids)) != 11:
                continue
            if any(not pid.startswith("00-") for pid in ids) or any(p in ("", "NA") for p in positions):
                continue
            key = (row["nflverse_game_id"], int(row["play_id"]))
            assert key not in units
            units[key] = dict(zip(ids, positions))

    filters = Counter()
    mix = Counter()
    incoming = Counter()
    exchanges = Counter()
    teams = defaultdict(Counter)
    down_distance = Counter()
    file_opener = gzip.open if pbp.suffix == ".gz" else open
    with file_opener(pbp, "rt", encoding="utf8", newline="") as file:
        previous = {}
        for row in csv.DictReader(file):
            game = row["game_id"]
            if row["season_type"] != "REG" or row["qtr"] not in ("1", "2", "3", "4"):
                continue
            if row["play_type"] not in ("pass", "run"):
                if row["play_type"] in ("punt", "kickoff", "field_goal", "extra_point"):
                    previous.pop(game, None)
                continue
            if row["down"] not in ("1", "2", "3", "4") or any(row[k] == "1" for k in ("two_point_attempt","qb_spike","qb_kneel")):
                previous.pop(game, None)
                continue
            key = (game, int(row["play_id"]))
            unit = units.get(key)
            if not unit or not row["defteam"] or row["fixed_drive"] in ("", "NA"):
                previous.pop(game, None)
                continue
            filters["matchedElevenDefenders"] += 1
            context = (row["defteam"], row["fixed_drive"], row["qtr"])
            old_context, prior, old_count = previous.get(game, (None, {}, 0))
            positions = Counter(unit.values())
            count = sum(positions[p] for p in BACKS)
            previous[game] = (context, unit, count)
            if count != 6:
                continue
            filters["exactSix"] += 1
            corners = sum(positions[p] for p in CORNERS)
            safeties = sum(positions[p] for p in SAFETIES)
            mix[f"{corners} corners, {safeties} safeties, {positions['DB']} unclassified DBs"] += 1
            if context != old_context or old_count != 5:
                continue
            filters["adjacentFiveToSix"] += 1
            arrived = unit.keys() - prior.keys()
            departed = prior.keys() - unit.keys()
            if len(arrived) != 1 or len(departed) != 1:
                continue
            arrival, departure = unit[next(iter(arrived))], prior[next(iter(departed))]
            if arrival not in BACKS or departure in BACKS:
                continue
            filters["oneNamedBackForOneNonBack"] += 1
            incoming[role(arrival)] += 1
            exchanges[role(departure)] += 1
            teams[row["defteam"]][role(arrival)] += 1
            if row["ydstogo"] not in ("", "NA"):
                long = int(float(row["ydstogo"])) >= 7
                day = "late" if int(row["down"]) >= 3 else "early"
                down_distance[day + ("7plus" if long else "under7")] += 1

    assert sum(mix.values()) == filters["exactSix"]
    assert sum(incoming.values()) == sum(exchanges.values()) == filters["oneNamedBackForOneNonBack"]
    return dict(sample=filters, composition=mix, entering=incoming, leaving=exchanges, teamEntries=teams, situationAtEntry=down_distance)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbp", type=Path)
    parser.add_argument("participation", type=Path, help="nflverse participation CSV with individual positions")
    args = parser.parse_args()
    print(json.dumps(observe(args.pbp, args.participation), indent=2, sort_keys=True))

