import csv
import gzip
import io
import json
import re
from collections import Counter, defaultdict
from urllib.request import urlopen

ROOT = "https://github.com/nflverse/nflverse-data/releases/download/"
SAFETY = {"S", "FS", "SS", "SAF"}
CORNER = {"CB", "LCB", "RCB", "NCB", "SCB"}

def rows(asset):
    with urlopen(ROOT + asset, timeout=45) as response:
        data = gzip.GzipFile(fileobj=response) if asset.endswith(".gz") else response
        yield from csv.DictReader(io.TextIOWrapper(data, encoding="utf-8-sig", newline=""))

def rank_shares(year):
    by_game = defaultdict(lambda: defaultdict(list))
    unspecified = 0
    for row in rows(f"snap_counts/snap_counts_{year}.csv"):
        if row["game_type"] != "REG" or not row["defense_pct"]:
            continue
        side = by_game[row["game_id"], row["team"]]
        share = float(row["defense_pct"])
        assert 0 <= share <= 1
        if row["position"] == "DB" and share > 0:
            unspecified += 1
        if row["position"] in CORNER:
            side["corner"].append(share)
        elif row["position"] in SAFETY:
            side["safety"].append(share)
    summary = Counter(teamGames=len(by_game), genericDBRows=unspecified)
    assert len(by_game) == 544
    for side in by_game.values():
        for position in ("corner", "safety"):
            shares = sorted(side[position], reverse=True)
            summary[position + "ThirdShareSum"] += shares[2] if len(shares) > 2 else 0
            summary[position + "TopTwoSharesSum"] += sum(shares[:2])
    return summary

def packages(year):
    regular = {(row["game_id"], row["play_id"]) for row in rows(f"pbp/play_by_play_{year}.csv.gz")
               if row["season_type"] == "REG" and row["play_type"] in {"run", "pass"}
               and row["two_point_attempt"] not in ("1", "1.0")}
    totals = defaultdict(Counter)
    for row in rows(f"pbp_participation/pbp_participation_{year}.csv"):
        key = row["nflverse_game_id"], row["play_id"]
        if key not in regular:
            continue
        regular.remove(key)
        if row["n_defense"] not in ("11", "11.0") or row["n_offense"] not in ("11", "11.0"):
            totals["excluded"]["nonElevenOrUnknownParticipation"] += 1
            continue
        offense = {k: int(n) for n, k in re.findall(r"(\d+)\s+([A-Z]+)", row["offense_personnel"])}
        defense = {k: int(n) for n, k in re.findall(r"(\d+)\s+([A-Z]+)", row["defense_personnel"])}
        if sum(offense.values()) != 11 or sum(defense.values()) != 11 or offense.get("QB") != 1:
            totals["excluded"]["unknownPersonnel"] += 1
            continue
        if "DB" in defense:
            totals["excluded"]["undifferentiatedDefensiveBacks"] += 1
            continue
        corners = sum(defense.get(pos, 0) for pos in CORNER)
        safeties = sum(defense.get(pos, 0) for pos in SAFETY)
        group = (str(offense.get("RB", 0) + offense.get("FB", 0)) + str(offense.get("TE", 0)))
        totals[group]["scrimmageSnaps"] += 1
        if corners + safeties != 5:
            continue
        totals[group]["fiveDefensiveBacks"] += 1
        if corners == 2 and safeties == 3:
            totals[group]["twoCornersThreeSafeties"] += 1
    totals["excluded"]["missingParticipation"] = len(regular)
    return totals

print(json.dumps({"rankShares": {year: rank_shares(year) for year in (2023, 2024)},
                  "participation2023": packages(2023)}, indent=2, sort_keys=True))
