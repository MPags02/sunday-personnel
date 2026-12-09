"""Compare fourth-and-goal calls and check the field-value explanation for #595."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
from statistics import mean

from compare import KINDS, present


def goal_band(spot, distance):
    if distance != 100 - spot or not 1 <= distance <= 9:
        return None
    if distance <= 2:
        return str(distance)
    return "3–4" if distance <= 4 else "5–9"


def ordinary_close(quarter, seconds, margin):
    return abs(margin) <= 8 and (quarter in (1, 3) or seconds > 120)


def add_call(counts, quarter, seconds, spot, distance, margin, choice, converted):
    band = goal_band(spot, distance)
    cuts = ["all fourth downs"]
    if band:
        cuts.append(f"goal, {band}")
        if ordinary_close(quarter, seconds, margin):
            cuts.append(f"ordinary one-score goal, {band}")
    for cut in cuts:
        counts[cut][choice] += 1
        if choice == "go" and converted:
            counts[cut]["converted"] += 1


def describe(counts):
    result = {}
    for cut, row in sorted(counts.items()):
        opportunities = sum(row[choice] for choice in set(KINDS.values()))
        result[cut] = dict(snaps=opportunities, tries=row["go"], converted=row["converted"],
                           go_pct=round(100 * row["go"] / opportunities, 2))
    return result


def nfl(path):
    counts = defaultdict(Counter)
    first_down_values = defaultdict(list)
    with gzip.open(path, "rt", encoding="utf-8-sig") as stream:
        for play in csv.DictReader(stream):
            if play["season_type"] != "REG" or play["qtr"] not in ("1", "2", "3", "4"):
                continue
            if play["play_type"] not in KINDS or any(present(play, flag) for flag in ("penalty", "qb_spike", "qb_kneel")):
                continue
            fields = [play[key] for key in ("yardline_100", "ydstogo", "quarter_seconds_remaining", "score_differential")]
            if not all(fields):
                continue
            to_goal, distance, seconds, margin = (int(float(value)) for value in fields)
            quarter = int(play["qtr"])
            spot = 100 - to_goal
            if (play["down"] == "1" and distance == 10 and play["ep"] and 1 <= spot <= 12
                    and ordinary_close(quarter, seconds, margin)):
                first_down_values[spot].append(float(play["ep"]))
            if play["down"] == "4":
                add_call(counts, quarter, seconds, spot, distance, margin, KINDS[play["play_type"]],
                         present(play, "fourth_down_converted"))
    return dict(calls=describe(counts), starting_field_value={
        spot: dict(n=len(values), nfl_ep=round(mean(values), 3), engine_ep=round(-0.32 + spot * 0.052, 3))
        for spot, values in sorted(first_down_values.items())
    })


def simulation(path, first_age=None):
    games = set()
    aggregate = defaultdict(Counter)
    by_seed = defaultdict(lambda: defaultdict(Counter))
    points = 0
    with path.open() as stream:
        for line in stream:
            game = json.loads(line)
            season = game.get("season")
            if first_age is not None:
                if season is None:
                    raise ValueError(f"Missing career season in {path}")
                if season < first_age:
                    continue
            identity = game["seed"], season, game["fixture"]
            if identity in games:
                raise ValueError(f"Duplicate fixture {identity} in {path}")
            games.add(identity)
            points += game["points"]
            for call in game["fourthDowns"]:
                add_call(aggregate, **call)
                add_call(by_seed[game["seed"]], **call)
    result = dict(games=len(games), points_per_team_game=round(points / (2 * len(games)), 4),
                  calls=describe(aggregate), by_seed={seed: describe(counts) for seed, counts in sorted(by_seed.items())})
    return games, result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="command", required=True)
    nfl_mode = modes.add_parser("nfl")
    nfl_mode.add_argument("paths", nargs="+", type=Path)
    sim_mode = modes.add_parser("simulation")
    sim_mode.add_argument("control", type=Path)
    sim_mode.add_argument("candidate", type=Path)
    sim_mode.add_argument("--first-age", type=int)
    args = parser.parse_args()

    if args.command == "nfl":
        results = {path.name: nfl(path) for path in args.paths}
    else:
        control_games, control = simulation(args.control, args.first_age)
        candidate_games, candidate = simulation(args.candidate, args.first_age)
        if control_games != candidate_games:
            raise ValueError("The two arms must use the same league seeds and fixtures")
        results = {"control": control, "candidate": candidate}
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
