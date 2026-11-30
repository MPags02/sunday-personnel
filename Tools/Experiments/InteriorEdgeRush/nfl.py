"""Compare listed six-DB personnel with the pass rush charted on each NFL dropback."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path

DB = {'CB','NB','S','SAF','FS','SS','DB'}
DL = {'DE','DT','NT','DL'}
LB = {'LB','ILB','OLB','MLB'}

def study(pbp, participation):
    eligible = {}
    with gzip.open(pbp, 'rt', encoding='utf8', newline='') as source:
        for row in csv.DictReader(source):
            if row['season_type'] != 'REG' or row['qtr'] not in ('1','2','3','4'):
                continue
            if row['play_type'] not in ('pass','run') or any(row[k]=='1' for k in ('qb_spike','qb_kneel','two_point_attempt')):
                continue
            key = (row['game_id'], int(row['play_id']))
            eligible[key] = row['defteam'], row['qb_dropback']=='1', row['sack']=='1'

    groups = defaultdict(Counter)
    teams = defaultdict(lambda: defaultdict(Counter))
    assignments = defaultdict(Counter)
    personnel = Counter()
    rushFourFronts = Counter()
    seen = set()
    with participation.open(encoding='utf8', newline='') as source:
        for row in csv.DictReader(source):
            key = row['nflverse_game_id'], int(row['play_id'])
            if key not in eligible: continue
            ids = row['defense_players'].split(';')
            positions = row['defense_positions'].split(';')
            if len(positions) != 11 or len(set(ids)) != 11 or len(ids) != 11: continue
            if any(not i.startswith('00-') for i in ids) or any(p in ('','NA') for p in positions): continue
            if sum(p in DB for p in positions) != 6: continue
            assert key not in seen, key
            seen.add(key)
            team, dropback, sack = eligible[key]
            dl = sum(p in DL for p in positions)
            lb = sum(p in LB for p in positions)
            if dl + lb != 5:
                group = 'otherListedPositions'
            else:
                group = f'{dl}DL-{lb}LB'
            edge = positions.count('DE') + positions.count('OLB')
            inside = positions.count('ILB')+positions.count('MLB')
            rush = row['number_of_pass_rushers']
            measuredRush = int(rush) if rush.isdigit() else None
            pressure = row['was_pressure'].strip().lower()
            personnel['allEligibleSixDB'] += 1
            for tally in (groups[group], teams[team][group]):
                tally['plays'] += 1
                if not dropback: continue
                tally['dropbacks'] += 1
                if measuredRush is None or not 1 <= measuredRush <= 11:
                    tally['zeroOrMissingRushCount'] += 1
                    continue
                tally['knownPassRushes'] += 1
                tally['rushed'+str(measuredRush)] += 1
                if pressure in ('true','false','1','0'):
                    tally['withPressureFlag'] += 1
                    if pressure in ('true','1'): tally['pressures'] += 1
                if sack: tally['sacksOnKnownRushes'] += 1
            if dropback and measuredRush and 1 <= measuredRush <= 11:
                assignments[group][f'{edge} listed DE/OLB, {inside} ILB/MLB, {measuredRush} rushers'] += 1
                if measuredRush == 4:
                    tackles = positions.count('DT') + positions.count('NT')
                    rushFourFronts[f'{edge} DE/OLB, {tackles} DT/NT'] += 1
                if group == '3DL-2LB' and 'OLB' in positions:
                    personnel['threeDLWithListedOLBKnownRushes'] += 1
                    if measuredRush == 4:
                        personnel['threeDLWithListedOLBExactlyFourRushers'] += 1
    assert sum(v['plays'] for v in groups.values())==len(seen)
    return {'filters':personnel,'groups':groups,'teams':teams,'byListedEdgeAndInsidePlayers':assignments,'fourRushersByListedEndAndTackleCount':rushFourFronts}

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('pbp',type=Path)
    parser.add_argument('participation',type=Path)
    args=parser.parse_args()
    print(json.dumps(study(args.pbp,args.participation),indent=2,sort_keys=True))
