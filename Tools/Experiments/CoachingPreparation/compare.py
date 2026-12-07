import collections
import json
import statistics
import sys
from pathlib import Path

TRAINING = tuple(range(48901, 48917, 2))
HOLDOUT = tuple(range(48917, 48933, 2))


def load(path):
    seasons = collections.defaultdict(dict)
    for line in Path(path).read_text().splitlines():
        game = json.loads(line)
        date = game["id"], game["week"], game["home"], game["away"]
        fixtures = seasons[game["seed"]]
        if date in fixtures:
            raise ValueError(f"Duplicate fixture: {date}")
        fixtures[date] = game
        stats = game["decisions"]
        if stats["plays"] != stats["go"] + stats["kicks"] + stats["punts"]:
            raise ValueError(f"Fourth downs do not reconcile: {date}")
    if set(seasons) != set(TRAINING + HOLDOUT) or any(len(fixtures) != 272 for fixtures in seasons.values()):
        raise ValueError(f"Missing complete seasons in {path}")
    return seasons


def measure(games):
    choices = collections.Counter()
    installation_weeks = []
    for game in games:
        choices.update(game["decisions"])
        if game["week"] <= 10:
            for side in ("home", "away"):
                if game[side] % 4 == 0:
                    installation_weeks.append(game[f"{side}Familiarity"])
    return {
        "points_per_team_game": sum(g["homePoints"] + g["awayPoints"] for g in games) / (2 * len(games)),
        "go_percent": 100 * choices["go"] / choices["plays"],
        "short_go_percent": 100 * choices["shortGo"] / choices["shortPlays"],
        "fourth_quarter_go_percent": 100 * choices["fourthQuarterGo"] / choices["fourthQuarterPlays"],
        "converted_percent": 100 * choices["converted"] / choices["go"],
        "sacks_per_attempt_plus_sack": 100 * choices["sacks"] / (choices["attempts"] + choices["sacks"]),
        "installing_offense_familiarity_percent": 100 * statistics.mean(installation_weeks),
    }


def compare(control, candidate):
    for label, seeds in (("main cohort", TRAINING), ("held-out cohort", HOLDOUT), ("combined", TRAINING + HOLDOUT)):
        pairs = []
        for seed in seeds:
            a, b = control[seed], candidate[seed]
            if a.keys() != b.keys():
                raise ValueError(f"Fixture mismatch for seed {seed}")
            for date in a:
                for side in ("home", "away"):
                    status = f"{side}Delegates"
                    if a[date][status] != b[date][status]:
                        raise ValueError(f"Different caller assignment for {seed} {date} {side}")
            pairs.append((measure(list(a.values())), measure(list(b.values()))))
        table = {}
        for field in pairs[0][0]:
            deltas = [b[field] - a[field] for a, b in pairs]
            table[field] = {
                "control": round(statistics.mean(a[field] for a, _ in pairs), 4),
                "candidate": round(statistics.mean(b[field] for _, b in pairs), 4),
                "paired_delta": round(statistics.mean(deltas), 4),
                "seed_range": [round(min(deltas), 4), round(max(deltas), 4)],
            }
        print(json.dumps({"sample": label, "games_per_arm": 272 * len(seeds), "results": table}, sort_keys=True))


if __name__ == "__main__":
    compare(load(sys.argv[1]), load(sys.argv[2]))
