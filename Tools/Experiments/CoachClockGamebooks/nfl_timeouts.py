"""Compare late-half coaching choices in regular and postseason NFL gamebooks."""
import argparse
import csv
import gzip
from collections import Counter
from itertools import groupby
from pathlib import Path


SNAP_TYPES = {"run", "pass", "field_goal", "punt", "qb_spike", "qb_kneel"}


def number(play, field):
    value = play.get(field)
    return int(float(value)) if value and value != "NA" else None


def next_snap(plays, index):
    previous = plays[index]
    interval = []
    for play in plays[index + 1:]:
        if play["qtr"] != previous["qtr"]:
            break
        interval.append(play)
        if number(play, "down") in (1, 2, 3, 4) and play["play_type"] in SNAP_TYPES:
            return play, interval
    return None, interval


def choices(plays):
    for i, play in enumerate(plays):
        quarter = number(play, "qtr")
        clock = number(play, "quarter_seconds_remaining")
        if quarter not in (2, 4) or clock is None or not 12 <= clock <= 110:
            continue
        if not any(number(play, name) == 1 for name in ("rush_attempt", "complete_pass", "sack")):
            continue
        if any(number(play, name) == 1 for name in ("penalty", "fumble", "out_of_bounds", "touchdown", "qb_kneel")):
            continue
        if any(word in play["desc"].lower() for word in ("penalty", "injur")):
            continue
        gain, spot = number(play, "yards_gained"), number(play, "yardline_100")
        if gain is None or spot is None:
            continue
        to_goal = spot - gain
        margin = number(play, "score_differential")
        offense_timeouts = number(play, "posteam_timeouts_remaining")
        defense_timeouts = number(play, "defteam_timeouts_remaining")
        down = number(play, "down")
        following, interval = next_snap(plays, i)
        if following and following["posteam"] != play["posteam"]:
            continue
        stops = [row["timeout_team"] for row in interval if number(row, "timeout") == 1]
        if (quarter == 2 and 19 <= clock <= 47 and down in (1, 2, 3)
                and to_goal <= 27 and offense_timeouts == 0 and not stops
                and not any("injur" in row["desc"].lower() for row in interval)):
            yield "Halftime kick opportunity", following["play_type"] if following else "expired", play
        if down != 3 or number(play, "first_down") != 0 or not following or number(following, "down") != 4:
            continue
        if not (offense_timeouts and defense_timeouts):
            continue
        remaining = number(play, "ydstogo") - gain
        if (quarter == 2 and clock >= 30 and to_goal >= 55 and abs(margin) <= 8 and remaining >= 3
                and following["play_type"] == "punt"):
            case = "Halftime punt, fourth-and-three or longer"
        elif quarter == 4 and clock <= 55 and to_goal <= 37 and margin == 0 and following["play_type"] == "field_goal":
            case = "Tied endgame field goal"
        else:
            continue
        charged = next((team for team in stops if team in (play["posteam"], play["defteam"])), None)
        who = "offense" if charged == play["posteam"] else "defense" if charged else "neither"
        yield case, who, play


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("seasons", nargs="+", type=Path, help="nflverse play_by_play_YEAR.csv.gz files")
    parser.add_argument("--plays", action="store_true", help="Print each counted game, play ID and choice")
    args = parser.parse_args()
    counts = Counter()
    for path in args.seasons:
        with gzip.open(path, "rt", encoding="utf-8-sig", newline="") as source:
            for game, rows in groupby(csv.DictReader(source), key=lambda p: p["game_id"]):
                for case, choice, play in choices(list(rows)):
                    counts[case, choice] += 1
                    if args.plays:
                        print(game, play["play_id"], case, choice, sep="\t")
    for (case, choice), total in sorted(counts.items()):
        print(case, choice, total, sep="\t")


if __name__ == "__main__":
    main()
