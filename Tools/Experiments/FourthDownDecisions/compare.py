"""Count fourth-down choices in regulation with the same bins for both engines and the NFL."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
from statistics import mean


KINDS = {"run": "go", "pass": "go", "punt": "punt", "field_goal": "kick"}


def section(spot):
    if spot <= 25:
        return "own 1–25"
    if spot <= 39:
        return "own 26–39"
    if spot <= 49:
        return "own 40–49"
    if spot <= 59:
        return "midfield to opp 41"
    if spot <= 69:
        return "opp 40–31"
    if spot <= 79:
        return "opp 30–21"
    if spot <= 89:
        return "opp 20–11"
    if spot <= 97:
        return "opp 10–3"
    return "opp 2–1"


def yards(distance):
    return str(distance) if distance <= 2 else "3–5" if distance <= 5 else "6–10" if distance <= 10 else "11+"


def score(margin):
    if margin < -8:
        return "trailing 9+"
    if margin <= -4:
        return "trailing 4–8"
    if margin < 0:
        return "trailing 1–3"
    if margin == 0:
        return "tied"
    return "leading 1–8" if margin <= 8 else "leading 9+"


def clock(quarter, seconds):
    if quarter == 4:
        return "Q4 0–2 min" if seconds <= 120 else "Q4 2–5 min" if seconds <= 300 else "Q4 over 5 min"
    if quarter == 2 and seconds <= 120:
        return "Q2 0–2 min"
    return "ordinary"


class Summary:
    def __init__(self):
        self.games = 0
        self.counts = defaultdict(Counter)

    def add(self, quarter, seconds, spot, distance, margin, choice, converted):
        field, need, lead, time = section(spot), yards(distance), score(margin), clock(quarter, seconds)
        keys = ["all", f"field/{field}", f"need/{need}", f"clock/{time}", f"score/{lead}",
                f"field and need/{field}/{need}", f"clock and score/{time}/{lead}", f"clock and need/{time}/{need}"]
        if time == "ordinary" and abs(margin) <= 8:
            keys.append(f"ordinary one-score field and need/{field}/{need}")
        for key in keys:
            self.counts[key][choice] += 1
            if choice == "go" and converted:
                self.counts[key]["converted"] += 1

    def result(self):
        def measures(counts):
            tries, punts, kicks, converted = (counts[key] for key in ("go", "punt", "kick", "converted"))
            total = tries + punts + kicks
            return {"snaps": total, "go": tries, "punt": punts, "kick": kicks, "converted": converted,
                    "go_pct": round(100 * tries / total, 2),
                    "go_per_team_game": round(tries / (2 * self.games), 4)}
        return {"games": self.games, "cuts": {k: measures(v) for k, v in sorted(self.counts.items())}}


def present(play, field):
    return play[field] in {"1", "1.0"}


def nfl(paths):
    totals = Summary()
    first_and_ten = defaultdict(list)
    for path in paths:
        games = set()
        with gzip.open(path, "rt", encoding="utf-8-sig") as stream:
            for play in csv.DictReader(stream):
                if play["season_type"] != "REG":
                    continue
                games.add(play["game_id"])
                if play["qtr"] not in {"1", "2", "3", "4"} or play["play_type"] not in KINDS:
                    continue
                if any(present(play, flag) for flag in ("penalty", "qb_spike", "qb_kneel")):
                    continue
                parts = [play[k] for k in ("quarter_seconds_remaining", "yardline_100", "ydstogo", "score_differential")]
                if not all(parts):
                    continue
                seconds, to_goal, distance, margin = [int(float(x)) for x in parts]
                spot = 100 - to_goal
                if play["down"] == "1" and distance == min(10, to_goal) and play["ep"]:
                    first_and_ten[spot // 5 * 5].append(float(play["ep"]))
                if play["down"] != "4" or distance < 1:
                    continue
                totals.add(int(play["qtr"]), seconds, spot, distance, margin, KINDS[play["play_type"]],
                           present(play, "fourth_down_converted"))
        totals.games += len(games)
    return totals.result() | {"first_down_ep": {spot: round(mean(values), 3) for spot, values in sorted(first_and_ten.items())}}


def simulation(path):
    totals = Summary()
    leagues = defaultdict(Summary)
    points = 0
    with path.open() as stream:
        for line in stream:
            row = json.loads(line)
            totals.games += 1
            league = leagues[row["seed"]]
            league.games += 1
            points += row["points"]
            for decision in row["fourthDowns"]:
                totals.add(**decision)
                league.add(**decision)
    return totals.result() | {
        "points_per_team_game": points / (2 * totals.games),
        "by_league": {seed: league.result()["cuts"]["all"] for seed, league in sorted(leagues.items())},
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("format", choices=("nfl", "sim"))
    parser.add_argument("paths", type=Path, nargs="+")
    args = parser.parse_args()
    result = nfl(args.paths) if args.format == "nfl" else {p.stem: simulation(p) for p in args.paths}
    print(json.dumps(result, indent=2))
