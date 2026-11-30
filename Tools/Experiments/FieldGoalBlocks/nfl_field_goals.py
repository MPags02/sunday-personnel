"""Count official field-goal outcomes in nflverse regular-season play-by-play CSV files."""
import argparse
import collections
import csv
import gzip
import json
from pathlib import Path

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('data', type=Path)
    args = parser.parse_args()
    report = {}
    for path in sorted(args.data.glob('play_by_play_*.csv.gz')):
        year = path.name.split('_')[-1].split('.')[0]
        if not year.isdigit():
            continue
        outcomes = collections.Counter()
        bands = {}
        touchdowns = []
        with gzip.open(path, 'rt', encoding='utf-8-sig', newline='') as source:
            for row in csv.DictReader(source):
                if row['season_type'] != 'REG' or row['field_goal_attempt'] != '1':
                    continue
                outcome = row['field_goal_result']
                assert outcome in ('made', 'missed', 'blocked'), (row['game_id'], row['play_id'], outcome)
                distance = int(float(row['kick_distance']))
                band = 'under40' if distance < 40 else '40to49' if distance < 50 else '50plus'
                outcomes[outcome] += 1
                bands.setdefault(band, collections.Counter())[outcome] += 1
                if outcome == 'blocked' and row['touchdown'] == '1':
                    touchdowns.append({'game': row['game_id'], 'play': int(row['play_id']), 'scoringTeam': row['td_team']})
        report[year] = {'results': outcomes, 'distance': bands, 'blockedWithTouchdown': touchdowns}
    assert report
    print(json.dumps(report, indent=2))

if __name__ == '__main__':
    main()
