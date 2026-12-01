"""Summarize 2021–25 NFL regular-season GSIS credits in nflverse play-by-play CSVs."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path


def inspect(folder):
    results = {}
    for year in range(2021, 2026):
        counts = Counter()
        roles = defaultdict(Counter)
        with (folder / f"roster_{year}.csv").open(encoding="utf-8-sig") as rosters:
            for player in csv.DictReader(rosters):
                if player["ngs_position"]:
                    roles[player["gsis_id"]][player["ngs_position"]] += 1
        with gzip.open(folder / f"play_by_play_{year}.csv.gz", "rt", encoding="utf-8") as source:
            for row in csv.DictReader(source):
                if row["season_type"] != "REG" or row["play_type"] not in ("pass", "run"):
                    continue
                first, second = row["tackle_for_loss_1_player_id"], row["tackle_for_loss_2_player_id"]
                split = bool(row["half_sack_1_player_id"] and row["half_sack_2_player_id"])
                if split:
                    counts["sharedSacks"] += 1
                    counts["sharedSacksWithIndividualLoss"] += bool(first or second)
                if not first:
                    continue
                kind = "sack" if row["sack"] == "1" else "run" if row["rush_attempt"] == "1" else "catch" if row["complete_pass"] == "1" else "other"
                counts[kind] += 1
                counts["twoLossCredits"] += bool(second)
                if kind in ("run", "catch") and float(row["yards_gained"] or 0) < 0:
                    counts["negativeRunsAndCatches"] += 1
                    if first in (row["solo_tackle_1_player_id"], row["tackle_with_assist_1_player_id"]):
                        counts["soloOrPrimaryMatched"] += 1
                    if first == row["assist_tackle_1_player_id"]:
                        counts["helperReceivedLoss"] += 1
                    if kind == "run" and all(row[k] != "1" for k in ("qb_kneel", "qb_scramble", "fumble", "penalty")):
                        counts["cleanDesignedRunLosses"] += 1
                        counts["middleLinebackerLosses"] += (roles[first].most_common(1) or [(None, 0)])[0][0] == "MLB"
        results[year] = dict(counts)
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv_directory", type=Path)
    print(json.dumps(inspect(parser.parse_args().csv_directory), indent=2))
