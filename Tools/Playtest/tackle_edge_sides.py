"""Count actual tackle/edge matchups in the NFL Big Data Bowl 2023 chart."""
import argparse
import csv
import gzip
import json
from collections import Counter, defaultdict
from pathlib import Path
from statistics import median


def rows(file):
    open_file = gzip.open if file.suffix == ".gz" else open
    with open_file(file, "rt", encoding="utf-8-sig", newline="") as stream:
        yield from csv.DictReader(stream)


def compare(pbp, scouting):
    legal = {}
    for row in rows(pbp):
        if (row["season_type"] == "REG" and row["two_point_attempt"] != "1"
            and row["qb_dropback"] == "1" and row["play_type"] != "no_play"):
            legal[row["old_game_id"], row["play_id"]] = row["sack"] == "1"
    by_play = defaultdict(list)
    for row in rows(scouting):
        key = row["gameId"], row["playId"]
        if key in legal:
            by_play[key].append(row)
    side = defaultdict(Counter)
    charges = Counter()
    for key, players in by_play.items():
        rushing = {p["nflId"] for p in players if p["pff_role"] == "Pass Rush" and
                   p["pff_positionLinedUp"] in ("LE", "RE", "LEO", "REO", "LOLB", "ROLB")}
        for p in players:
            spot = p["pff_positionLinedUp"]
            if p["pff_role"] != "Pass Block" or spot not in ("LT", "RT"):
                continue
            if legal[key] and p["pff_sackAllowed"] in ("1", "1.0"):
                charges[spot] += 1
            foe = p["pff_nflIdBlockedPlayer"].split(".")[0]
            if foe in rushing:
                side[foe][spot] += 1
    eligible = [c for c in side.values() if c.total() >= 80]
    shares = [min(c["LT"], c["RT"]) / c.total() for c in eligible]
    return dict(legal=len(by_play), games=len({g for g, _ in by_play}),
                tackleCharges=dict(charges), matchups=dict(sum(side.values(),Counter())),
                qualified=len(shares), usedBoth=sum(s > 0 for s in shares), tenPctBoth=sum(s >= .1 for s in shares),
                medianLesserSide=median(shares),
                neverCrossed=sum(s == 0 for s in shares), mostBalanced=max(shares))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("play_by_play", type=Path)
    parser.add_argument("scouting", type=Path)
    args = parser.parse_args()
    print(json.dumps(compare(args.play_by_play, args.scouting), indent=2, sort_keys=True))
