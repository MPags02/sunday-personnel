"""Compare consecutive same-drive downs and possessions in regular-season play-by-play."""
import argparse
import csv
from datetime import datetime
import gzip
import json
from pathlib import Path
from statistics import mean

SCRIMMAGE = {"run", "pass", "qb_kneel", "qb_spike"}
SNAPS = SCRIMMAGE | {"punt", "field_goal"}
GAME_SNAPS = {"run", "completion", "incompletion", "interception", "sack", "scramble", "fumble", "kneel",
              "punt", "fieldGoal", "missedKick"}
GAME_SCRIMMAGE = GAME_SNAPS - {"punt", "fieldGoal", "missedKick"}


class Totals:
    def __init__(self):
        self.pairs = {}
        self.games = 0
        self.points = 0
        self.drives = 0
        self.snaps = 0

    def add(self, group, seconds, live=None):
        rows = self.pairs.setdefault(group, [])
        rows.append((seconds, live))

    def result(self):
        def summarize(rows):
            seconds = sorted(row[0] for row in rows)
            live = [row[1] for row in rows if row[1] is not None]
            elapsed = [total - duration for total, duration in rows if duration is not None]
            return {
                "n": len(rows), "snap_interval": round(mean(seconds), 2),
                "p10": seconds[len(seconds) // 10], "median": seconds[len(seconds) // 2],
                "p90": seconds[len(seconds) * 9 // 10],
                **({"live": round(mean(live), 2), "runoff": round(mean(elapsed), 2), "timed": len(live)}
                   if live else {}),
            }
        return {
            "games": self.games, "points/team/game": round(self.points / (2 * self.games), 3),
            "regulation possessions/team/game": round(self.drives / (2 * self.games), 3),
            "scrimmage snaps/team/game": round(self.snaps / (2 * self.games), 3),
            "pairs": {key: summarize(rows) for key, rows in sorted(self.pairs.items())},
        }


def situation(quarter, seconds, margin):
    if quarter == 4 and seconds <= 300:
        return "fourth-leading" if margin > 0 else "fourth-trailing" if margin < 0 else "fourth-tied"
    return "late-first-half" if quarter == 2 and seconds <= 120 else "ordinary"


def category(quarter, seconds, margin, boundary, incomplete, kicker):
    if incomplete:
        return "incomplete"
    if boundary:
        return "boundary-late" if quarter == 2 and seconds <= 120 or quarter == 4 and seconds <= 300 else "boundary-early"
    return "inbounds-" + ("kick-unit" if kicker else situation(quarter, seconds, margin))


def flag(play, key):
    return play[key] in {"1", "1.0"}


def live_time(play):
    if not play["end_clock_time"] or not play["time_of_day"]:
        return None
    start = datetime.fromisoformat(play["time_of_day"].replace("Z", "+00:00"))
    end = datetime.fromisoformat(play["end_clock_time"].replace("Z", "+00:00"))
    seconds = (end - start).total_seconds()
    return seconds if 0 < seconds <= 20 else None


def reference(paths):
    totals = Totals()
    for path in paths:
        drives = set()
        scores = {}
        last = None
        with gzip.open(path, "rt", encoding="utf-8-sig") as stream:
            for current in csv.DictReader(stream):
                if current["season_type"] != "REG":
                    continue
                game = current["game_id"]
                if current["total_home_score"] and current["total_away_score"]:
                    scores[game] = int(current["total_home_score"]) + int(current["total_away_score"])
                if current["qtr"] not in {"1", "2", "3", "4"}:
                    last = None
                    continue
                eligible = current["play_type"] in SNAPS and current["down"] and current["posteam"] and current["fixed_drive"]
                if eligible and not flag(current, "penalty"):
                    drives.add((game, current["fixed_drive"], current["posteam"]))
                    totals.snaps += current["play_type"] in SCRIMMAGE
                previous, last = last, current
                if not eligible or not previous or previous["game_id"] != game:
                    continue
                if (previous["play_type"] not in SCRIMMAGE or previous["posteam"] != current["posteam"]
                        or previous["fixed_drive"] != current["fixed_drive"] or previous["qtr"] != current["qtr"]
                        or any(flag(previous, key) for key in ("penalty", "touchdown", "fumble_lost"))
                        or flag(current, "penalty") or "injured" in previous["desc"].lower()):
                    continue
                if not previous["score_differential"] or not previous["quarter_seconds_remaining"] or not current["quarter_seconds_remaining"]:
                    continue
                start = int(previous["quarter_seconds_remaining"])
                elapsed = start - int(current["quarter_seconds_remaining"])
                if not 1 <= elapsed <= 60:
                    continue
                live = live_time(previous)
                if live is not None and live > elapsed + 1:
                    live = None
                kind = category(int(previous["qtr"]), start, int(previous["score_differential"]),
                                flag(previous, "out_of_bounds"), flag(previous, "incomplete_pass") or flag(previous, "qb_spike"),
                                current["play_type"] in {"punt", "field_goal"})
                totals.add(kind, elapsed, live)
                if kind.startswith("inbounds") and kind != "inbounds-kick-unit":
                    call = "no-huddle" if flag(current, "no_huddle") else "huddle"
                    totals.add(f"{kind}/{call}", elapsed, live)
        totals.drives += len(drives)
        totals.games += len(scores)
        totals.points += sum(scores.values())
    return totals.result()


def simulation(path):
    totals = Totals()
    with path.open() as stream:
        for line in stream:
            game = json.loads(line)
            totals.games += 1
            totals.points += game["homePoints"] + game["awayPoints"]
            score = {game["home"]: 0, game["away"]: 0}
            holder = None
            for play, following in zip(game["plays"], game["plays"][1:] + [None]):
                quarter, offense, kind = play["quarter"], play["offense"], play["kind"]
                if quarter > 4:
                    break
                opponent = game["away"] if offense == game["home"] else game["home"]
                margin = score[offense] - score[opponent]
                score[offense] += max(0, play["points"])
                score[opponent] += max(0, -play["points"])
                if kind in GAME_SNAPS:
                    if holder != offense:
                        totals.drives += 1
                        holder = offense
                    totals.snaps += kind in GAME_SCRIMMAGE
                if (play["endsDrive"] or kind == "kickoff" or following is None
                        or quarter == 2 and following["quarter"] == 3):
                    holder = None
                if (kind not in GAME_SCRIMMAGE or play["endsDrive"] or play["stopped"] or not following
                        or quarter != following["quarter"] or offense != following["offense"] or following["kind"] not in GAME_SNAPS):
                    continue
                elapsed = play["seconds"] - following["seconds"]
                if not 1 <= elapsed <= 60:
                    continue
                group = category(quarter, play["seconds"], margin, play["boundary"], kind == "incompletion",
                                 following["kind"] in {"punt", "fieldGoal", "missedKick"})
                totals.add(group, elapsed)
    return totals.result()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("format", choices=("nfl", "sim"))
    parser.add_argument("paths", type=Path, nargs="+")
    args = parser.parse_args()
    results = reference(args.paths) if args.format == "nfl" else {path.stem: simulation(path) for path in args.paths}
    print(json.dumps(results, indent=2))
