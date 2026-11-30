"""Compare defensive back usage against tight ends with different previous receiving work."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
import re

DEFENSIVE_BACKS = {"CB", "DB", "NB", "S", "SAF", "SS", "FS"}
METRICS = ("atLeastFive", "exactFive", "sixOrMore", "offensiveDropbacks")


def charted_unit(row, side):
    players = row[f"{side}_players"].split(";")
    positions = row[f"{side}_positions"].split(";")
    if len(players) != 11 or len(set(players)) != 11 or len(positions) != 11:
        return []
    if any(not player.startswith("00-") for player in players) or any(pos in ("", "NA") for pos in positions):
        return []
    return list(zip(players, positions))


def regular_season_plays(filename):
    plays = {}
    with gzip.open(filename, "rt", encoding="utf8", newline="") as source:
        for row in csv.DictReader(source):
            if row["season_type"] != "REG" or row["qtr"] not in ("1", "2", "3", "4") or row["down"] not in ("1", "2", "3", "4"):
                continue
            if row["play_type"] not in ("pass", "run") or any(row[key] == "1" for key in ("qb_kneel", "qb_spike", "two_point_attempt")):
                continue
            if row["ydstogo"] in ("NA", "") or row["yardline_100"] in ("NA", "") or not row["defteam"]:
                continue
            distance = float(row["ydstogo"])
            band = ("early" if int(row["down"]) <= 2 else "late") + ("Short" if distance <= 3 else "Medium" if distance <= 6 else "Long")
            clock = row["quarter_seconds_remaining"]
            late_half = row["qtr"] in ("2", "4") and clock not in ("", "NA") and float(clock) <= 120
            situation = (row["defteam"], band, "red" if float(row["yardline_100"]) <= 20 else "field", "lateHalf" if late_half else "normal")
            play_key = (row["game_id"], int(row["play_id"]))
            plays[play_key] = (int(row["week"]), situation, row["posteam"], row["qb_dropback"] == "1", row["receiver_player_id"])
    return plays


def charted_weeks(plays, filename):
    weeks = defaultdict(list)
    with filename.open(encoding="utf8", newline="") as source:
        for row in csv.DictReader(source):
            key = (row["nflverse_game_id"], int(row["play_id"]))
            if key not in plays:
                continue
            tight_ends = tuple(player for player, pos in charted_unit(row, "offense") if pos == "TE")
            if not tight_ends:
                continue
            personnel = {pos: int(count) for count, pos in re.findall(r"(\d+)\s+([A-Z]+)", row["offense_personnel"])}
            is_twelve = (personnel.get("RB", 0) + personnel.get("FB", 0) == 1 and
                         personnel.get("TE") == 2 and personnel.get("WR") == 2 and len(tight_ends) == 2)
            defense = charted_unit(row, "defense")
            backs = sum(pos in DEFENSIVE_BACKS for _, pos in defense) if defense else None
            week, situation, team, dropback, target = plays[key]
            weeks[week].append((situation, team, dropback, target, tight_ends, is_twelve, backs))
    return weeks


def matched_difference(groups):
    weight_sum = 0
    strata = 0
    deltas = Counter()
    support = Counter()
    for roles in groups.values():
        if len(roles) != 2:
            continue
        high, low = roles["bothFrequentlyTargeted"], roles["atLeastOneRarelyTargeted"]
        weight = min(high["plays"], low["plays"])
        for label, counts in roles.items():
            support[label] += counts["plays"]
        weight_sum += weight
        strata += 1
        for key in METRICS:
            deltas[key] += weight * (high[key] / high["plays"] - low[key] / low["plays"])
    return {"strata": strata, "weight": weight_sum, "playsInComparableStrata": support,
            "percentagePointDifference": {k: round(100 * v / weight_sum, 3) for k, v in deltas.items()}}


def compare(weeks, lower, upper):
    history = {}
    coverage = Counter()
    groups = defaultdict(lambda: defaultdict(Counter))
    pairs = defaultdict(lambda: defaultdict(Counter))
    totals = defaultdict(Counter)
    by_down = defaultdict(lambda: defaultdict(Counter))
    for week, plays in sorted(weeks.items()):
        recent = defaultdict(Counter)
        for past, counts in history.items():
            if past >= week - 8:
                for player, count in counts.items():
                    recent[player].update(count)
        week_counts = defaultdict(Counter)
        for situation, team, dropback, target, tight_ends, is_twelve, backs in plays:
            if dropback:
                for player in tight_ends:
                    count = week_counts[(team, player)]
                    count["dropbacks"] += 1
                    count["targets"] += target == player
            if not is_twelve or backs is None:
                continue
            coverage["twoTEWithNamedUnits"] += 1
            tape = [recent[(team, player)] for player in tight_ends]
            if min(count["dropbacks"] for count in tape) < 40:
                continue
            coverage["bothWithFortyPriorDropbacks"] += 1
            second_rate = min(count["targets"] / count["dropbacks"] for count in tape)
            if second_rate >= upper:
                role = "bothFrequentlyTargeted"
            elif second_rate <= lower:
                role = "atLeastOneRarelyTargeted"
            else:
                continue
            values = {"plays": 1, "exactFive": int(backs == 5), "atLeastFive": int(backs >= 5),
                      "sixOrMore": int(backs >= 6), "offensiveDropbacks": int(dropback)}
            for counter in (groups[situation][role], pairs[situation + (team,)][role], totals[role], by_down[situation[1]][role]):
                counter.update(values)
        history[week] = week_counts
    return {"coverage": coverage, "totals": totals, "byDownDistance": by_down,
            "sameDefenseDownFieldAndClock": matched_difference(groups),
            "sameOffenseDefenseDownFieldAndClock": matched_difference(pairs)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbp", type=Path)
    parser.add_argument("participation", type=Path)
    args = parser.parse_args()
    weeks = charted_weeks(regular_season_plays(args.pbp), args.participation)
    results = {f"{low:.2f}/{high:.2f}": compare(weeks, low, high)
               for low, high in [(0.08, 0.12), (0.08, 0.15), (0.10, 0.15)]}
    print(json.dumps(results, indent=2, sort_keys=True))
