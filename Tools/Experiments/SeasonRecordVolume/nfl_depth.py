import collections
import json
import pathlib
import sys

from nfl import PLAYER_FIELDS, integer, load_csv


LEADERS = {
    "passingYards": ("attempts", "completions", "passingYards"),
    "receptions": ("targets", "receptions", "receivingYards"),
    "receivingYards": ("targets", "receptions", "receivingYards"),
}
PASSING_FIELDS = LEADERS["passingYards"]
RECEIVING_FIELDS = LEADERS["receptions"]


def number(row, field):
    value = row[field]
    return None if value in ("", "NA") else int(float(value))


def depth_band(air):
    if air is None:
        return "untraced"
    if air < 0:
        return "behind line"
    if air < 10:
        return "0–9"
    if air < 20:
        return "10–19"
    return "20+"


class Profile:
    def __init__(self):
        self.total = collections.Counter()
        self.by_depth = collections.defaultdict(collections.Counter)

    def record(self, row, yards):
        air = number(row, "air_yards")
        caught = integer(row, "complete_pass") == 1
        outcome = dict(opportunities=1, catches=int(caught), yards=yards)
        if caught and air is not None:
            to_goal = number(row, "yardline_100")
            caught_depth = min(air, to_goal) if to_goal is not None else air
            outcome.update(chartedCatches=1, chartedYards=yards,
                           air=caught_depth, afterCatch=yards - caught_depth)
        self.total.update(outcome)
        self.by_depth[depth_band(air)].update(outcome)

    def result(self, booked, fields):
        from_book = dict(zip(("opportunities", "catches", "yards"), (booked[key] for key in fields)))
        return {
            "booked": from_book,
            "filmMinusBooked": {key: self.total[key] - count for key, count in from_book.items()},
            "total": self.total,
            "byDepth": self.by_depth,
        }


def season(folder, year):
    players = collections.defaultdict(collections.Counter)
    league = collections.Counter()
    fields = set(PASSING_FIELDS + RECEIVING_FIELDS)
    for row in load_csv(folder / f"players-{year}.csv.gz"):
        if row["player_id"] in ("", "NA"):
            continue
        totals = {field: integer(row, PLAYER_FIELDS[field]) for field in fields}
        players[row["player_id"]].update(totals)
        league.update(totals)
    leaders = {
        field: max(players, key=lambda player: (players[player][field], player))
        for field in LEADERS
    }

    passing, receiving = Profile(), Profile()
    leader_film = {field: Profile() for field in leaders}
    game_count = set()
    for row in load_csv(folder / f"pbp-{year}.csv.gz"):
        if row["season_type"] != "REG":
            continue
        game_count.add(row["game_id"])
        if row["play_type"] == "no_play" or integer(row, "two_point_attempt") or integer(row, "sack"):
            continue
        if not integer(row, "pass_attempt"):
            continue
        passer = row["passer_player_id"]
        receiver = row["receiver_player_id"]
        if passer not in ("", "NA"):
            yards = integer(row, "passing_yards")
            passing.record(row, yards)
            if passer == leaders["passingYards"]:
                leader_film["passingYards"].record(row, yards)
        if receiver not in ("", "NA"):
            yards = integer(row, "receiving_yards")
            receiving.record(row, yards)
            for field in ("receptions", "receivingYards"):
                if receiver == leaders[field]:
                    leader_film[field].record(row, yards)
    if len(game_count) not in (271, 272):
        raise ValueError(f"Unexpected regular-season game count for {year}: {len(game_count)}")
    return {
        "year": year,
        "games": len(game_count),
        "passing": passing.result(league, PASSING_FIELDS),
        "receiving": receiving.result(league, RECEIVING_FIELDS),
        "leaders": {
            field: {"playerID": leaders[field], **leader_film[field].result(players[leaders[field]], stats)}
            for field, stats in LEADERS.items()
        },
    }


if __name__ == "__main__":
    directory = pathlib.Path(sys.argv[1])
    for season_year in range(2021, 2026):
        print(json.dumps(season(directory, season_year), sort_keys=True), flush=True)
