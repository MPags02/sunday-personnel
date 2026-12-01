"""Compare every scheduled right and league rivalry/rest distributions on matched slates."""
import argparse
from collections import Counter, defaultdict
import csv
from itertools import groupby
import json
from pathlib import Path


def fictional(path):
    raw = json.loads(path.read_text(encoding="utf8"))
    return {year: [(g["id"], g["week"], g["home"], g["away"], g["home"] // 4 == g["away"] // 4)
                   for g in games] for year, games in raw.items()}


def real(path):
    result = defaultdict(list)
    with path.open(encoding="utf-8-sig", newline="") as stream:
        for g in csv.DictReader(stream):
            if g["game_type"] == "REG" and 2021 <= int(g["season"]) <= 2026:
                result[g["season"]].append((g["game_id"], int(g["week"]), g["home_team"],
                                            g["away_team"], g["div_game"] == "1"))
    # NFL.com retains this canceled fixture on the published Week 17 schedule.
    # Include its venue/date for travel and rest schedules only. It has no score.
    canceled = ("2022_17_BUF_CIN", 17, "CIN", "BUF", False)
    if not any(g[:4] == canceled[:4] for g in result["2022"]):
        result["2022"].append(canceled)
    return result


def dates(games):
    clubs = defaultdict(list)
    for _, week, home, away, _ in games:
        clubs[home].append((week, away, True))
        clubs[away].append((week, home, False))
    ordered = {club: sorted(rows) for club, rows in clubs.items()}
    byes = {}
    for club, rows in ordered.items():
        played = {week for week, _, _ in rows}
        assert len(played) == len(rows) == 17
        byes[club], = set(range(1, 19)) - played
    return ordered, byes


def summarize(label, calendars):
    gaps, weekly, stands, unequal, annual_middle, short_pairs = (Counter() for _ in range(6))
    same_team_games = Counter()
    finals = defaultdict(set)
    for year, games in calendars.items():
        assert len(games) == 272
        clubs, byes = dates(games)
        division_weeks = Counter(w for _, w, _, _, div in games if div)
        assert division_weeks[18] == 16 and sum(division_weeks.values()) == 96
        weekly.update(division_weeks[w] for w in range(1, 18))
        annual_middle[sum(division_weeks[w] for w in range(4, 16))] += 1
        series = defaultdict(list)
        for _, week, home, away, div in games:
            if div:
                series[tuple(sorted((home, away)))].append((week, home))
            if week == 18:
                finals[home].add((away, True))
                finals[away].add((home, False))
        short = 0
        for pair in series.values():
            (first, host), (second, other_host) = sorted(pair)
            assert host != other_host
            gaps[second - first] += 1
            short += second - first <= 3
        short_pairs[short] += 1
        for club, rows in clubs.items():
            stands[max(len(list(group)) for _, group in groupby(rows, key=lambda g: g[2]))] += 1
            unequal[sum(byes[opponent] + 1 == week and byes[club] + 1 != week
                        for week, opponent, _ in rows)] += 1
            same_team_games.update(after[0] - before[0] for before, after in zip(rows, rows[1:])
                                   if before[1] == after[1])
    middle = sum(k * n for k, n in annual_middle.items())
    print(label, "middle division games", middle, "/", len(calendars) * 96,
          "annual range", (min(annual_middle), max(annual_middle)))
    for title, values in [("division games per nonfinal week", weekly), ("home-and-away rematch gap", gaps),
                          ("pairs meeting within three weeks per season", short_pairs),
                          ("consecutive team games vs same opponent, weeks apart", same_team_games),
                          ("longest venue stand per team-season", stands),
                          ("opponents with an unequal bye advantage per club", unequal),
                          ("distinct finale opponent/venue by club", Counter(map(len, finals.values())))]:
        print(title, sorted(values.items()))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for key in ("baseline", "candidate", "nfl"):
        cli.add_argument(key, type=Path)
    args = cli.parse_args()
    old, new, nfl = fictional(args.baseline), fictional(args.candidate), real(args.nfl)
    assert old.keys() == new.keys()
    for year in old:
        rights = lambda rows: sorted((i, h, a) for i, _, h, a, _ in rows)
        assert rights(old[year]) == rights(new[year])
        assert dates(old[year])[1] == dates(new[year])[1]
    print("Matched fixture IDs, home fields, opponents and individual bye dates", len(new) * 272, "fixtures")
    for label, calendars in [("Baseline", old), ("Candidate", new), ("NFL", nfl)]:
        summarize(label, calendars)
