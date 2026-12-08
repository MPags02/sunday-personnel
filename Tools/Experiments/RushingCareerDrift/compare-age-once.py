"""Compare the exact age-once patch with its public parent over 16 seasons."""

from collections import Counter, defaultdict
import json
from pathlib import Path
from random import Random
from statistics import fmean
import sys


SEEDS = (381021, 381047, 381073, 381091, 381107, 381131, 381163, 381191)
SEASONS = range(1, 17)
ARMS = ("control", "age-once")


def load(directory, arm):
    matches = {}
    for seed in SEEDS:
        file = directory / f"{arm}-{seed}.jsonl"
        for line in file.read_text().splitlines():
            row = json.loads(line)
            key = (row["seed"], row["season"])
            if row["seed"] != seed or row["season"] not in SEASONS or key in matches:
                raise ValueError(f"Unexpected or repeated season {key} in {file}")
            games = row["games"]
            if len(games) != 272 or len({g["fixture"] for g in games}) != 272:
                raise ValueError(f"Incomplete fixture list at {key}")
            teams = Counter(team for game in games for team in (game["home"], game["away"]))
            if teams != dict.fromkeys(range(32), 17):
                raise ValueError(f"Unbalanced season at {key}")
            if len({(game["week"], game[side]) for game in games for side in ("home", "away")}) != 544:
                raise ValueError(f"A club played twice in a week at {key}")
            for game in games:
                if not 1 <= game["week"] <= 18 or min(game["homePoints"], game["awayPoints"]) < 0:
                    raise ValueError(f"Invalid fixture at {key}")
                for name in ("designed", "homeBacks", "awayBacks"):
                    result = game[name]
                    if not 0 <= result["stuffed"] + result["long"] <= result["carries"]:
                        raise ValueError(f"Invalid rushing totals at {key}")
                if game["homeBacks"]["carries"] + game["awayBacks"]["carries"] > game["designed"]["carries"]:
                    raise ValueError(f"Back carries exceed all designed runs at {key}")
            for timestamp in ("opening", "closing"):
                roster = row[timestamp]
                if not (0 <= roster["rated80Age30"] <= roster["rated80"] <= roster["backs"]
                        and 0 <= roster["ceilings"] <= roster["backs"]
                        and 0 < roster["averageSpeed"] <= 100):
                    raise ValueError(f"Invalid backfield roster at {key}")
            matches[key] = row
    if len(matches) != 128:
        raise ValueError(f"Missing seasons for {arm}")
    return matches


def summarize(row):
    games = row["games"]
    clubs = defaultdict(Counter)
    all_designs = Counter()
    for game in games:
        all_designs.update(game["designed"])
        for side in ("home", "away"):
            clubs[game[side]].update(game[side + "Backs"])
    total_back_yards = sum(club["yards"] for club in clubs.values())
    total_back_carries = sum(club["carries"] for club in clubs.values())
    club_ypc = sorted(club["yards"] / club["carries"] for club in clubs.values())
    points = sum(g["homePoints"] + g["awayPoints"] for g in games)
    return {
        "80+ backs on opening rosters": row["opening"]["rated80"],
        "80+ backs age 30+ on opening rosters": row["opening"]["rated80Age30"],
        "Opening roster RB speed": row["opening"]["averageSpeed"],
        "Designed-run yards per carry": all_designs["yards"] / all_designs["carries"],
        "RB handoff yards per carry": total_back_yards / total_back_carries,
        "Bottom-eight club RB handoff yards per carry": fmean(club_ypc[:8]),
        "Stuffed designed runs per 100": 100 * all_designs["stuffed"] / all_designs["carries"],
        "20+ yard designed runs per 100": 100 * all_designs["long"] / all_designs["carries"],
        "Points per club-game": points / (2 * len(games)),
    }


def paired_interval(values):
    rng = Random(381)
    draws = sorted(fmean(rng.choices(values, k=len(values))) for _ in range(8000))
    return draws[199], draws[7799]


def report(directory):
    before, after = [load(directory, arm) for arm in ARMS]
    for seed in SEEDS:
        if before[(seed, 1)] != after[(seed, 1)]:
            raise ValueError(f"Opening rosters or first-season play diverged before the annual change for {seed}")
    matched = {key: (summarize(before[key]), summarize(after[key])) for key in before}
    print("# Removing duplicate annual running-back wear on current main\n")
    print("Eight paired 16-season careers cover 34,816 regular-season fixtures per arm. All opening rosters and "
          "season-one fixture and rushing outcomes matched before the first annual review. The 80+ count uses active "
          "opening-roster running backs with an unrounded engine position grade of at least 80. Intervals resample "
          "whole paired careers.\n")
    print("| Career season | Measure | Released | Age once | Paired difference [95% interval] |")
    print("| ---: | --- | ---: | ---: | ---: |")
    for season in (1, 6, 10, 16):
        pairs = [matched[(seed, season)] for seed in SEEDS]
        for name in pairs[0][0]:
            first = [pair[0][name] for pair in pairs]
            second = [pair[1][name] for pair in pairs]
            changes = [new - old for old, new in zip(first, second)]
            lo, hi = paired_interval(changes)
            print(f"| {season} | {name} | {fmean(first):.3f} | {fmean(second):.3f} | "
                  f"{fmean(changes):+.3f} [{lo:+.3f}, {hi:+.3f}] |")


if __name__ == "__main__":
    report(Path(sys.argv[1]))
