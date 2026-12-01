"""Count genuine scrambles per eligible dropback under the same FTN pressure flag and missing-data rules."""

import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path

import duckdb


def study(books, charts):
    db = duckdb.connect()
    report = {}
    for file in sorted(charts.glob('pbp_participation_*.parquet')):
        year = int(file.stem.split('_')[-1])
        reads = {(int(g), int(p)): (pressure, coverage, rushers, time) for g,p,pressure,coverage,rushers,time in db.sql(
            'select old_game_id,play_id,was_pressure,defense_man_zone_type,number_of_pass_rushers,time_to_throw from read_parquet(?)', params=[str(file)]).fetchall()}
        total, by_cover, by_down, passers = Counter(), defaultdict(Counter), defaultdict(Counter), defaultdict(Counter)
        with gzip.open(books / f'play_by_play_{year}.csv.gz', 'rt', encoding='utf-8-sig') as stream:
            for play in csv.DictReader(stream):
                if (play['season_type'] != 'REG' or play['qb_dropback'] != '1' or play['penalty'] != '0' or
                    play['two_point_attempt'] != '0' or play['qb_spike'] == '1' or play['qb_kneel'] == '1' or
                    play['play_type'] not in ('run', 'pass')):
                    continue
                is_run = play['qb_scramble'] == '1' and play['play_type'] == 'run'
                label = 'scrambles' if is_run else ('sacks' if play['sack'] == '1' else 'passes')
                pressure, coverage, rushers, time = reads.get((int(play['old_game_id']), int(play['play_id'])), (None,None,None,None))
                status = 'unknown' if pressure is None else ('pressure' if pressure else 'noPressure')
                athlete = str((play['rusher_player_id'] if is_run else play['passer_id']) or 'unknown')
                for row in (total, by_cover[coverage or 'unknown'], by_down[play['down']], passers[athlete]):
                    row[f'{status}Dropbacks'] += 1
                    row[f'{status}_{label}'] += 1
                    if is_run:
                        row[f'{status}_rushYards'] += int(play['yards_gained'])
                        row[f'{status}_rushFirstDowns'] += play['first_down_rush'] == '1'
                        row[f'{status}_rushTouchdowns'] += play['rush_touchdown'] == '1'
                        row[f'{status}_scramblesWithThrowTime'] += time is not None and time > 0
                        row[f'{status}_scramblesWithRushCount'] += rushers is not None
        qualifying = [r for pid,r in passers.items() if pid != 'unknown' and r['noPressureDropbacks']+r['pressureDropbacks'] >= 200]
        report[year] = {'all': total, 'byCoverage': by_cover, 'byDown': by_down, '200DropbackPassers': len(qualifying),
                        'qualifyingPassersWithScramblesFromBoth': sum(bool(r['noPressure_scrambles'] and r['pressure_scrambles']) for r in qualifying)}
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('play_by_play','participation','output'):
        parser.add_argument(name,type=Path)
    a = parser.parse_args()
    a.output.write_text(json.dumps(study(a.play_by_play,a.participation),indent=2,sort_keys=True))
