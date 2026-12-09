"""Count short-field runs and the breakaway model's pursuit opportunities."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path

BANDS = ((1, 1), (2, 4), (5, 9), (10, 14), (15, 20))


def band(spot):
    lower, upper = next((a, b) for a, b in BANDS if a <= spot <= b)
    return str(lower) if lower == upper else f"{lower}–{upper}"


def display(row):
    carries = row["carries"]
    gains = row["gainsOfFive"]
    return dict(row) | {
        "yardsPerCarry": round(row["yards"] / carries, 3),
        "touchdownPct": round(100 * row["touchdowns"] / carries, 2),
        "noGainPct": round(100 * row["noGain"] / carries, 2),
        "fivePlusPct": round(100 * gains / carries, 2),
        "fivePlusScoredPct": round(100 * row["gainsOfFiveScored"] / gains, 2) if gains else None,
    }


def flag(play, key):
    return play.get(key) in {"1", "1.0"}


def nfl(paths):
    exact = defaultdict(Counter)
    by_band = defaultdict(Counter)
    by_season = {}
    for path in paths:
        season = defaultdict(Counter)
        with gzip.open(path, "rt", encoding="utf-8-sig") as stream:
            for play in csv.DictReader(stream):
                if play["season_type"] != "REG" or play["play_type"] != "run":
                    continue
                if any(flag(play, key) for key in ("qb_kneel", "qb_scramble", "penalty")):
                    continue
                if not play["yardline_100"] or not play["yards_gained"]:
                    continue
                spot = int(float(play["yardline_100"]))
                if not 1 <= spot <= 20:
                    continue
                yards = int(float(play["yards_gained"]))
                score = flag(play, "rush_touchdown")
                delta = dict(carries=1, yards=yards, touchdowns=int(score), noGain=int(yards <= 0),
                             gainsOfFive=int(yards >= 5), gainsOfFiveScored=int(yards >= 5 and score),
                             fumblesLost=int(flag(play, "fumble_lost")))
                exact[spot].update(delta)
                by_band[band(spot)].update(delta)
                season[band(spot)].update(delta)
        by_season[path.stem.removesuffix(".csv")] = {k: display(v) for k, v in season.items()}
    return {
        "bySpot": {k: display(v) for k, v in sorted(exact.items())},
        "byBand": {k: display(v) for k, v in by_band.items()},
        "bySeason": by_season,
    }


def simulation(path, first_age):
    by_band = defaultdict(Counter)
    by_spot = defaultdict(Counter)
    races = defaultdict(Counter)
    goal_line_support = defaultdict(Counter)
    handoffs = defaultdict(lambda: defaultdict(Counter))
    identities = set()
    games = 0
    with path.open() as stream:
        for line in stream:
            season = json.loads(line)
            if season["season"] < first_age:
                continue
            identity = season["seed"], season["season"]
            if identity in identities:
                raise ValueError(f"Duplicate league season {identity}")
            identities.add(identity)
            report = season["report"]
            if report["games"] != 272:
                raise ValueError(f"Incomplete regular season {identity}")
            games += report["games"]
            for spot, values in report["designedRuns"].items():
                by_spot[int(spot)].update(values)
                by_band[band(int(spot))].update(values)
            for spot, by_contact in report["handoffContact"].items():
                classified = sum(row["carries"] for row in by_contact.values())
                original = report["runsByType"][spot]["Other handoffs"]["carries"]
                if classified != original:
                    raise ValueError(f"Handoff counts disagree at the {spot} in league season {identity}")
                for contact, row in by_contact.items():
                    handoffs[band(int(spot))][contact].update(row)
            for spot, values in report["breakawayRaces"].items():
                if not 0 <= values["noEligiblePursuitBeforeProjectedTouchdown"] <= values["projectedTouchdowns"] <= values["races"]:
                    raise ValueError(f"Pursuit counts disagree at the {spot} in league season {identity}")
                races[band(int(spot))].update(values)
            for spot, row in report.get("goalLineSupport", {}).items():
                if not all(0 <= row[k] <= row["fittedRaces"] for k in ("supportFirst", "jointWraps")):
                    raise ValueError(f"Support counts disagree at the {spot} in league season {identity}")
                goal_line_support[band(int(spot))].update(row)
    if not identities:
        raise ValueError(f"No season reached age {first_age}")
    return {
        "seasons": len(identities), "games": games,
        "bySpot": {k: display(v) for k, v in sorted(by_spot.items())},
        "byBand": {k: display(v) for k, v in by_band.items()},
        "handoffsByContact": {b: {k: display(v) for k, v in values.items()} for b, values in handoffs.items()},
        "breakawayRaces": races,
        "goalLineSupport": goal_line_support,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="command", required=True)
    league = modes.add_parser("nfl")
    league.add_argument("paths", type=Path, nargs="+")
    replay = modes.add_parser("simulation")
    replay.add_argument("path", type=Path)
    replay.add_argument("--first-age", type=int, default=2)
    args = parser.parse_args()
    result = nfl(args.paths) if args.command == "nfl" else simulation(args.path, args.first_age)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
