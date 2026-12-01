"""Count the losing club's last nonscoring chance from nflverse's 2021–25 regular-season play-by-play CSVs."""
import argparse
from collections import Counter
import csv
import gzip
from itertools import groupby
from pathlib import Path


KINDS = {"pass", "run", "field_goal", "punt", "qb_spike", "qb_kneel", "extra_point"}


def count_game(rows, counts):
    last = rows[-1]
    counts["regular-season games"] += 1
    margin = int(last["home_score"]) - int(last["away_score"])
    if not 1 <= abs(margin) <= 8:
        return
    counts["finished one score apart"] += 1
    loser = last["away_team"] if margin > 0 else last["home_team"]
    plays = [r for r in rows if r["play_type"] in KINDS]
    indices = [i for i, r in enumerate(plays) if r["posteam"] == loser]
    if not indices:
        return
    index = indices[-1]
    play = plays[index]
    period, seconds = int(play["qtr"]), int(float(play["quarter_seconds_remaining"]))
    if period < 4 or period == 4 and seconds > 120:
        return
    # The same one-score deficit existed before the snap and no subsequent scoring changed the result.
    if not play["score_differential"] or int(float(play["score_differential"])) != -abs(margin):
        return
    if any(int(float(p["total_home_score"])) != int(last["home_score"]) or
           int(float(p["total_away_score"])) != int(last["away_score"]) for p in plays[index:]):
        return
    kind = play["play_type"]
    if kind == "field_goal" and play["field_goal_result"] in {"missed", "blocked"} and abs(margin) <= 3:
        cause = "missed or blocked tying/winning field goal"
    elif play["interception"] == "1" or play["fumble_lost"] == "1":
        cause = "turnover"
    elif kind in {"run", "pass"} and play["fourth_down_failed"] == "1":
        cause = "failed fourth down"
    elif kind in {"run", "pass"} and index == len(plays) - 1 and play["qb_spike"] != "1":
        cause = "last live run/pass"
    else:
        return
    counts[cause] += 1


def main(directory):
    totals = Counter()
    for year in range(2021, 2026):
        with gzip.open(directory / f"play_by_play_{year}.csv.gz", "rt", encoding="utf-8-sig", newline="") as file:
            regular = (r for r in csv.DictReader(file) if r["season_type"] == "REG")
            for _, game in groupby(regular, key=lambda r: r["game_id"]):
                count_game(list(game), totals)
    for label, n in totals.items():
        print(f"{label}: {n}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    main(parser.parse_args().directory)
