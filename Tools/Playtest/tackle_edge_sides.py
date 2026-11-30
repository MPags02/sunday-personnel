"""Count actual tackle/edge matchups in the NFL Big Data Bowl 2023 chart."""
import argparse
import csv
import gzip
import json
from collections import Counter, defaultdict
from pathlib import Path
from statistics import correlation, median


def rows(file):
    open_file = gzip.open if file.suffix == ".gz" else open
    with open_file(file, "rt", encoding="utf-8-sig", newline="") as stream:
        yield from csv.DictReader(stream)


def compare(pbp, scouting):
    legal = {}
    defending = {}
    period = {}
    for row in rows(pbp):
        if (row["season_type"] == "REG" and row["two_point_attempt"] != "1"
            and row["qb_dropback"] == "1" and row["play_type"] != "no_play"):
            key = row["old_game_id"], row["play_id"]
            legal[key] = row["sack"] == "1"
            defending[key] = row["defteam"]
            period[key] = 0 if int(row["week"]) <= 4 else 1
    by_play = defaultdict(list)
    for row in rows(scouting):
        key = row["gameId"], row["playId"]
        if key in legal:
            by_play[key].append(row)
    side = defaultdict(Counter)
    team_edges = defaultdict(Counter)
    side_pressures = defaultdict(Counter)
    half = defaultdict(Counter)
    individual_games = defaultdict(Counter)
    charges = Counter()
    for key, players in by_play.items():
        rushing = {p["nflId"]: p for p in players if p["pff_role"] == "Pass Rush" and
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
                half[foe, period[key]][spot] += 1
                individual_games[foe, key[0]][spot] += 1
                team = defending[key]
                team_edges[team, foe][spot] += 1
                if any(rushing[foe][column] in ("1", "1.0") for column in ("pff_hit", "pff_sack", "pff_hurry")):
                    side_pressures[team, foe][spot] += 1
    eligible = [c for c in side.values() if c.total() >= 80]
    shares = [min(c["LT"], c["RT"]) / c.total() for c in eligible]
    primary_keys = []
    for team in sorted({t for t, _ in team_edges}):
        _, rusher = max((counts.total(), foe) for (t, foe), counts in team_edges.items() if t == team)
        primary_keys.append((team, rusher))
    most_used = [team_edges[key] for key in primary_keys]
    repeated = [id for id in side if all(half[id, p].total() >= 35 for p in (0, 1))]
    rt_share = [[half[id, p]["RT"] / half[id, p].total() for id in repeated] for p in (0, 1)]
    game_shares = [c["RT"] / c.total() for (id,_), c in individual_games.items()
                   if id in repeated and c.total() >= 15]
    return dict(legal=len(by_play), games=len({g for g, _ in by_play}),
                tackleCharges=dict(charges), matchups=dict(sum(side.values(),Counter())),
                primaryEndTackleSlots=dict(sum(most_used, Counter())),
                primaryEndPressures=dict(sum((side_pressures[key] for key in primary_keys), Counter())),
                primaryEndsFavoringRT=sum(c["RT"] > c["LT"] for c in most_used),
                primaryEndsFavoringLT=sum(c["LT"] > c["RT"] for c in most_used),
                repeatPlayers=len(repeated), sideCorrelationAcrossHalves=correlation(*rt_share),
                repeatGames=len(game_shares), repeatGamesBothSides=sum(0 < x < 1 for x in game_shares),
                medianGameLesserSide=median(min(x, 1 - x) for x in game_shares),
                qualified=len(shares), usedBoth=sum(s > 0 for s in shares), tenPctBoth=sum(s >= .1 for s in shares),
                medianLesserSide=median(shares),
                neverCrossed=sum(s == 0 for s in shares), mostBalanced=max(shares))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("play_by_play", type=Path)
    parser.add_argument("scouting", type=Path)
    args = parser.parse_args()
    print(json.dumps(compare(args.play_by_play, args.scouting), indent=2, sort_keys=True))
