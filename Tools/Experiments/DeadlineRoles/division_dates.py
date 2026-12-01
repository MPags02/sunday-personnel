"""Count division games by week in a sim calendar export and the NFL schedule table."""
import argparse
from collections import Counter
import csv
from itertools import groupby
import json
from pathlib import Path


def report(label, division_weeks, stretches):
    middle = sum(division_weeks[week] for week in range(4, 16))
    print(label, 'division games in Weeks 4–15 / total', middle, '/', sum(division_weeks.values()),
          'Week 18', division_weeks[18], 'by week', sorted(division_weeks.items()))
    print('Home/road stands of five or more by first/last week', sorted(stretches.items()))


def count(games):
    division_weeks, stretches = Counter(), Counter()
    for year, fixtures in games.items():
        for week, home, away, division in fixtures:
            if division:
                division_weeks[week] += 1
        for team in {home for _, home, _, _ in fixtures}:
            home_away = sorted((week, home == team) for week, home, away, _ in fixtures if team in (home, away))
            for _, group in groupby(home_away, key=lambda g: g[1]):
                stand = list(group)
                if len(stand) >= 5:
                    stretches[stand[0][0], stand[-1][0]] += 1
    return division_weeks, stretches


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('calendars', type=Path, help='ObserveByes.swift JSON export')
    parser.add_argument('nfl', type=Path, help='nflverse/nfldata data/games.csv')
    args = parser.parse_args()
    calendars = json.loads(args.calendars.read_text(encoding='utf8'))
    fictional = {year: [(g['week'], g['home'], g['away'], g['home'] // 4 == g['away'] // 4) for g in games]
                 for year, games in calendars.items()}
    report('Sim', *count(fictional))
    actual = {}
    with args.nfl.open(encoding='utf-8-sig', newline='') as stream:
        for row in csv.DictReader(stream):
            year = int(row['season'])
            if row['game_type'] == 'REG' and 2021 <= year <= 2026:
                actual.setdefault(year, []).append((int(row['week']), row['home_team'], row['away_team'], row['div_game'] == '1'))
    report('NFL', *count(actual))
