"""Measure NFL back rushing variation and what travels with a returning lead back."""

import argparse
from collections import Counter, defaultdict
import csv
from dataclasses import dataclass
import gzip
import hashlib
from itertools import pairwise
import json
from math import sqrt
from pathlib import Path
import random
from statistics import fmean, variance

YES = {"1", "1.0"}
MISSING = {"", "NA"}
BACK_POSITIONS = {"RB", "FB", "HB"}
FRANCHISE = {"OAK": "LV", "SD": "LAC", "STL": "LA", "LAR": "LA",
             "JAC": "JAX", "WSH": "WAS"}


@dataclass(frozen=True, slots=True)
class Carry:
    team: str
    game: str
    player: str
    name: str
    yards: float
    context: tuple[int, str, str]


@dataclass(frozen=True, slots=True)
class RushingLine:
    carries: int
    yards: float
    adjusted_yards: float

    @property
    def ypc(self):
        return self.yards / self.carries

    @property
    def adjusted_ypc(self):
        return self.adjusted_yards / self.carries


def roster_positions(path):
    by_team = defaultdict(set)
    league = defaultdict(set)
    with path.open(newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            if row["gsis_id"] in MISSING or row["position"] in MISSING:
                continue
            is_back = row["position"] in BACK_POSITIONS
            team = FRANCHISE.get(row["team"], row["team"])
            by_team[team, row["gsis_id"]].add(is_back)
            league[row["gsis_id"]].add(is_back)
    return by_team, league


def situation(down, yards_to_go, goal):
    distance = "short" if yards_to_go <= 2 else "medium" if yards_to_go <= 6 else "long"
    field = "red zone" if goal <= 20 else "backed up" if goal >= 80 else "middle"
    return down, distance, field


def read_year(plays, rosters):
    carries = []
    counts = Counter()
    by_team, league = roster_positions(rosters)
    with gzip.open(plays, mode="rt", newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            if row["season_type"] != "REG" or row["two_point_attempt"] in YES:
                continue
            if row["rush_attempt"] not in YES:
                continue
            counts["allRushAttempts"] += 1
            if row["play_type"] == "no_play":
                counts["rushAttemptsLabeledNoPlay"] += 1
            if (row["play_type"] != "run" or row["qb_scramble"] in YES or row["lateral_rush"] in YES
                    or row["aborted_play"] in YES):
                continue
            team, player = row["posteam"], row["rusher_player_id"]
            team = FRANCHISE.get(team, team)
            position = by_team.get((team, player)) or league.get(player)
            if position not in ({True}, {False}):
                counts["unclassifiedRuns"] += 1
                continue
            if position == {False}:
                counts["otherRushers"] += 1
                continue
            fields = ("posteam", "down", "ydstogo", "yardline_100", "yards_gained")
            if any(row[field] in MISSING for field in fields):
                counts["backRunsMissingContext"] += 1
                continue
            yards_to_go = float(row["ydstogo"])
            goal = float(row["yardline_100"])
            context = situation(int(float(row["down"])), yards_to_go, goal)
            carries.append(Carry(team, row["game_id"], player, row["rusher_player_name"], float(row["yards_gained"]), context))
    counts["backCarries"] = len(carries)
    if len({carry.team for carry in carries}) != 32:
        raise ValueError(f"{plays}: expected all 32 clubs")
    if counts["unclassifiedRuns"] > counts["allRushAttempts"] / 100:
        raise ValueError(f"{plays}: roster join left too many runs unidentified")
    return carries, counts


def adjusted_groups(carries):
    league_yards, team_yards = defaultdict(list), defaultdict(list)
    for carry in carries:
        league_yards[carry.context].append(carry.yards)
        team_yards[carry.team, carry.context].append(carry.yards)
    league = {context: (sum(yards), len(yards)) for context, yards in league_yards.items()}
    by_team = {key: (sum(yards), len(yards)) for key, yards in team_yards.items()}
    overall = fmean(carry.yards for carry in carries)
    games, players = defaultdict(list), defaultdict(list)
    names = {}
    for carry in carries:
        yards, attempts = league[carry.context]
        own_yards, own_attempts = by_team[carry.team, carry.context]
        peers = attempts - own_attempts
        expectation = (yards - own_yards) / peers if peers >= 32 else overall
        sample = carry.yards, carry.yards - expectation
        games[carry.team, carry.game].append(sample)
        players[carry.team, carry.player].append(sample)
        names[carry.player] = carry.name
    return games, players, names


def rushing_line(samples):
    return RushingLine(len(samples), sum(y for y, _ in samples), sum(y for _, y in samples))


def build_season(carries, counts):
    games, samples, names = adjusted_groups(carries)
    teams = defaultdict(list)
    for (team, _), runs in games.items():
        teams[team].append(rushing_line(runs))

    club_lines, game_noise, adjusted_noise = {}, [], []
    for team, boxes in teams.items():
        line = RushingLine(sum(game.carries for game in boxes),
                            sum(game.yards for game in boxes), sum(game.adjusted_yards for game in boxes))
        club_lines[team] = line
        count = len(boxes)
        assert 16 <= count <= 17
        scale = count / ((count - 1) * line.carries ** 2)
        game_noise.append(scale * sum((game.yards - line.ypc * game.carries) ** 2 for game in boxes))
        adjusted_noise.append(scale * sum((game.adjusted_yards - line.adjusted_ypc * game.carries) ** 2 for game in boxes))
    players = {key: rushing_line(plays) for key, plays in samples.items()}
    lead = {}
    teams_by_player = defaultdict(set)
    for (team, player), line in players.items():
        teams_by_player[player].add(team)
        if team not in lead or (-line.carries, player) < (-players[team, lead[team]].carries, lead[team]):
            lead[team] = player

    def spread(value, noise):
        observed = variance(value)
        sampling = fmean(noise)
        return {"observed": sqrt(observed), "sampling": sqrt(sampling),
                "remaining": sqrt(max(0, observed - sampling))}

    summary = {
        "counts": counts,
        "backYPC": sum(line.yards for line in club_lines.values()) / counts["backCarries"],
        "rawClubYPCSD": spread([line.ypc for line in club_lines.values()], game_noise),
        "adjustedClubYPCSD": spread([line.adjusted_ypc for line in club_lines.values()], adjusted_noise),
    }
    return summary, club_lines, players, lead, teams_by_player, names


def transitions(seasons, minimum_carries):
    movers, stayers = [], []
    for before_year, after_year in pairwise(sorted(seasons)):
        _, before, old_players, old_lead, previous_teams, _ = seasons[before_year]
        _, after, new_players, new_lead, current_teams, names = seasons[after_year]
        for team, arrival in sorted(new_lead.items()):
            incumbent = old_lead[team]
            if len(previous_teams[arrival]) != 1 or current_teams[arrival] != {team}:
                continue
            previous_team = next(iter(previous_teams[arrival]))
            if arrival != incumbent and previous_team == team:
                continue
            prior = old_players[previous_team, arrival]
            outgoing = old_players[team, incumbent]
            new = new_players[team, arrival]
            if min(prior.carries, outgoing.carries, new.carries) < minimum_carries:
                continue
            row = {
                "year": after_year, "team": team, "previousTeam": previous_team,
                "back": names[arrival], "priorCarries": prior.carries, "newCarries": new.carries,
                "priorQualityGap": prior.ypc - outgoing.ypc,
                "adjustedPriorQualityGap": prior.adjusted_ypc - outgoing.adjusted_ypc,
                "clubYPCChange": after[team].ypc - before[team].ypc,
                "adjustedClubYPCChange": after[team].adjusted_ypc - before[team].adjusted_ypc,
                "incomingRushShare": new.carries / after[team].carries,
            }
            (movers if arrival != incumbent else stayers).append(row)
    return movers, stayers


def slope(rows, x, y):
    if len(rows) < 3:
        return None
    mean_x = fmean(row[x] for row in rows)
    squared = sum((row[x] - mean_x) ** 2 for row in rows)
    if squared <= 0:
        return None
    mean_y = fmean(row[y] for row in rows)
    return sum((row[x] - mean_x) * (row[y] - mean_y) for row in rows) / squared


def summarize_movers(rows, x, y):
    point = slope(rows, x, y)
    interval = None
    groups = defaultdict(list)
    for row in rows:
        groups[row["team"]].append(row)
    if point is not None and len(groups) >= 6:
        clusters = list(groups.values())
        generator = random.Random(314)
        draws = [slope([row for cluster in generator.choices(clusters, k=len(clusters)) for row in cluster], x, y)
                 for _ in range(2000)]
        valid = sorted(value for value in draws if value is not None)
        interval = [valid[int(p * (len(valid) - 1))] for p in (.025, .975)] if valid else None
    return {"count": len(rows), "destinationClubs": len(groups), "slope": point,
            "teamBootstrap95": interval}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbp", type=Path)
    parser.add_argument("rosters", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--first-season", default=2016, choices=range(2016, 2023), type=int)
    args = parser.parse_args()

    seasons, sources = {}, {}
    for year in range(args.first_season, 2026):
        pbp = args.pbp / f"play_by_play_{year}.csv.gz"
        roster = args.rosters / f"roster_{year}.csv"
        seasons[year] = build_season(*read_year(pbp, roster))
        sources[year] = {path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in (pbp, roster)}
    validation = seasons[2024][0]["counts"]
    if validation["allRushAttempts"] != 14687:
        raise ValueError(f"2024 NFL record book lists 14,687 rushes. Found {validation['allRushAttempts']:,}.")
    summaries = {year: season[0] for year, season in seasons.items()}
    pooled = {"backCarries": sum(season["counts"]["backCarries"] for season in summaries.values())}
    for measure in ("rawClubYPCSD", "adjustedClubYPCSD"):
        pooled[measure] = {
            key: sqrt(fmean(season[measure][key] ** 2 for season in summaries.values()))
            for key in ("observed", "sampling", "remaining")
        }
    report = {"sourceSHA256": sources, "seasons": summaries, "acrossSeasons": pooled}
    for minimum in (80, 100, 150):
        movers, stayers = transitions(seasons, minimum)
        summary = {
            "raw": summarize_movers(movers, "priorQualityGap", "clubYPCChange"),
            "adjusted": summarize_movers(movers, "adjustedPriorQualityGap", "adjustedClubYPCChange"),
            "sameLeadCount": len(stayers),
            "sameLeadAdjustedChangeSD": sqrt(variance(row["adjustedClubYPCChange"] for row in stayers)),
        }
        if minimum == 100:
            summary["through2024"] = summarize_movers([row for row in movers if row["year"] < 2025],
                                                      "adjustedPriorQualityGap", "adjustedClubYPCChange")
            summary["heldOut2025"] = summarize_movers([row for row in movers if row["year"] == 2025],
                                                     "adjustedPriorQualityGap", "adjustedClubYPCChange")
            summary["movers"] = movers
        report.setdefault("transitionsByMinimumCarries", {})[minimum] = summary
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
