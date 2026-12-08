"""Compare single-club lead-back transitions using the checked NFL method."""

from collections import defaultdict
import json
from pathlib import Path
import random
from statistics import fmean, stdev
import sys

from nfl import RushingLine, slope, transitions

COHORTS = {
    "first-four": (381021, 381047, 381073, 381091),
    "second-four": (381107, 381131, 381163, 381191),
}


def ledger(path):
    records = [json.loads(line) for line in path.read_text().splitlines()]
    indexed = {(row["seed"], row["season"]): row for row in records}
    if len(indexed) != len(records):
        raise ValueError(f"{path}: duplicate season")
    return indexed


def season_data(lines, expected):
    if len({(row["club"], row["player"], row["situation"]) for row in lines}) != len(lines):
        raise ValueError("Duplicate club, player and situation")
    league_by_situation = defaultdict(lambda: [0, 0])
    club_by_situation = defaultdict(lambda: [0, 0])
    for row in lines:
        club, situation = row["club"], row["situation"]
        assert 0 <= club < 32 and 0 <= situation < 36 and row["carries"] > 0
        for total in (league_by_situation[situation], club_by_situation[club, situation]):
            total[0] += row["carries"]
            total[1] += row["yards"]
    carries = sum(value[0] for value in league_by_situation.values())
    yards = sum(value[1] for value in league_by_situation.values())
    if (carries, yards) != (expected["carries"], expected["yards"]):
        raise ValueError("Lead-back ledger does not reconcile with the released handoffs")
    overall = yards / carries
    players = defaultdict(lambda: [0, 0, 0.0])
    clubs = defaultdict(lambda: [0, 0, 0.0])
    for row in lines:
        club, player, situation = row["club"], row["player"], row["situation"]
        league_count, league_yards = league_by_situation[situation]
        own_count, own_yards = club_by_situation[club, situation]
        peers = league_count - own_count
        expectation = (league_yards - own_yards) / peers if peers >= 32 else overall
        for line in (players[club, player], clubs[club]):
            line[0] += row["carries"]
            line[1] += row["yards"]
            line[2] += row["yards"] - row["carries"] * expectation
    assert set(clubs) == set(range(32))
    club_lines = {club: RushingLine(*values) for club, values in clubs.items()}
    player_lines = {key: RushingLine(*values) for key, values in players.items()}
    lead = {}
    teams = defaultdict(set)
    names = {}
    for (club, player), line in player_lines.items():
        teams[player].add(club)
        names[player] = str(player)
        if club not in lead or (-line.carries, player) < (-player_lines[club, lead[club]].carries, lead[club]):
            lead[club] = player
    return None, club_lines, player_lines, lead, teams, names


def validate(reference, added, cohort):
    original, extra = ledger(reference), ledger(added)
    expected = {(seed, season) for seed in COHORTS[cohort] for season in range(1, 7)}
    if set(original) != expected or set(extra) != expected:
        raise ValueError(f"{cohort}: incomplete or unexpected careers")
    return {
        seed: {year: season_data(extra[seed, year]["lines"], original[seed, year]["report"]["backfield"])
               for year in range(1, 7)}
        for seed in COHORTS[cohort]
    }


def clustered_interval(groups, x, y):
    point = slope([row for group in groups for row in group], x, y)
    if point is None or len(groups) < 6:
        return point, None
    generator = random.Random(314)
    draws = []
    for _ in range(2000):
        draw = [row for group in generator.choices(groups, k=len(groups)) for row in group]
        estimate = slope(draw, x, y)
        if estimate is not None:
            draws.append(estimate)
    draws.sort()
    interval = [draws[int(p * (len(draws) - 1))] for p in (.025, .975)] if draws else None
    return point, interval


def fmt(point, interval=None):
    if point is None:
        return "Unavailable"
    return f"{point:+.3f}" + (f" [{interval[0]:+.3f}, {interval[1]:+.3f}]" if interval else "")


def report(directory):
    engines = {}
    for cohort in COHORTS:
        engines.update(validate(directory / f"{cohort}.jsonl", directory / f"{cohort}-lead.jsonl", cohort))
    nfl_path = Path(__file__).with_name("nfl-results.json")
    nfl = json.loads(nfl_path.read_text())["transitionsByMinimumCarries"]
    print("# Lead-back moves in the released engine and NFL")
    print()
    print("The eight six-season careers reproduce all 48 checked released ledgers. The new ledger reconciles")
    print("all player and situation counts to the same running-back handoff yardage in each season.")
    print()
    print("| Minimum carries | Source | Lead-back moves | Raw slope | Adjusted slope | Same lead | Adjusted change SD with same lead |")
    print("| ---: | --- | ---: | ---: | ---: | ---: | ---: |")
    rows = {}
    for minimum in (80, 100, 150):
        data = [transitions(seasons, minimum) for seasons in engines.values()]
        movers = [m for m, _ in data]
        stayers = [r for _, s in data for r in s]
        raw = clustered_interval(movers, "priorQualityGap", "clubYPCChange")
        adjusted = clustered_interval(movers, "adjustedPriorQualityGap", "adjustedClubYPCChange")
        count = sum(map(len, movers))
        same_lead_sd = stdev(row["adjustedClubYPCChange"] for row in stayers) if len(stayers) >= 2 else None
        print(f"| {minimum} | Engine | {count} | {fmt(*raw)} | {fmt(*adjusted)} | {len(stayers)} | {fmt(same_lead_sd)} |")
        reference = nfl[str(minimum)]
        raw, adjusted = reference["raw"], reference["adjusted"]
        print(f"| {minimum} | NFL 2016–25 | {adjusted['count']} | {fmt(raw['slope'], raw['teamBootstrap95'])} | "
              f"{fmt(adjusted['slope'], adjusted['teamBootstrap95'])} | {reference['sameLeadCount']} | "
              f"{fmt(reference['sameLeadAdjustedChangeSD'])} |")
        if minimum == 100:
            rows = dict(zip(engines, movers))
    print()
    print("At 100 carries, the eight engine careers contribute these counts and mean destination shares.")
    print()
    print("| Seed | Moves | New lead share of destination handoffs |")
    print("| ---: | ---: | ---: |")
    for seed, group in rows.items():
        share = f"{fmean(row['incomingRushShare'] for row in group):.1%}" if group else "Unavailable"
        print(f"| {seed} | {len(group)} | {share} |")
    print()
    print("The slope relates the incoming back’s prior YPC advantage over the outgoing lead to")
    print("the destination club’s change in YPC. Adjusted yards subtract the other clubs’ mean")
    print("at the same down, distance and field zone, with the season mean for rare situations.")
    print("Intervals resample whole simulated careers or NFL destination clubs. Lead-back moves")
    print("coincide with changes in blocking, opponents, usage and health, so the slopes are associations.")
    print("Engine carries are RB handoffs. The NFL set also includes designed FB and HB carries.")


if __name__ == "__main__":
    options = sys.argv[1:]
    if len(options) == 4 and options[0] == "check":
        validate(Path(options[1]), Path(options[2]), options[3])
    elif len(options) == 2 and options[0] == "report":
        report(Path(options[1]))
    else:
        raise SystemExit("Expected check REFERENCE LEDGER COHORT or report DIRECTORY")
