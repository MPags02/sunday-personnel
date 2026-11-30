"""Report NFL defensive back counts against 11 and 12 personnel by down and distance."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path
import re
import duckdb

def positions(raw):
    return Counter({position:int(count) for count,position in re.findall(r'(\d+)\s+([A-Z]+)',raw or '')})

def study(pbp, participation):
    states={}
    with gzip.open(pbp,'rt',encoding='utf8',newline='') as source:
        for r in csv.DictReader(source):
            if r['season_type']!='REG' or r['qtr'] not in ('1','2','3','4') or r['play_type'] not in ('pass','run'):
                continue
            if any(r[k]=='1' for k in ('two_point_attempt','qb_spike','qb_kneel')) or not r['defteam']:
                continue
            if r['down'] not in ('1','2','3','4') or r['ydstogo'] in ('','NA'):
                continue
            down,yards=int(r['down']),int(float(r['ydstogo']))
            if down<=2:
                state='earlyShort' if yards <= 3 else 'earlyMediumOrLong'
            else:
                state='lateShort' if yards <= 3 else 'lateMedium' if yards <= 6 else 'lateLong'
            states[(r['game_id'],int(r['play_id']))]=state
    reader=duckdb.read_parquet if participation.suffix=='.parquet' else duckdb.read_csv
    rows=reader(str(participation)).project('nflverse_game_id, play_id, defense_personnel, offense_personnel').fetchall()
    counts=defaultdict(lambda:defaultdict(Counter))
    seen=set()
    for game,play,defense,offense in rows:
        key=(game,play)
        if key not in states: continue
        assert key not in seen
        seen.add(key)
        d,o=positions(defense),positions(offense)
        backs=sum(d[k] for k in ('DB','CB','S','SAF','SS','FS','NB'))
        if sum(d.values())!=11 or backs==0: continue
        group={(1,1,3):'threeWR',(1,2,2):'twoTE'}.get((o['RB']+o['FB'],o['TE'],o['WR']))
        if not group: continue
        band='fourOrFewer' if backs<5 else 'five' if backs==5 else 'six' if backs==6 else 'sevenOrMore'
        for situation in ('all',states[key]):
            counts[group][situation][band]+=1
    return counts

if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('pbp',type=Path)
    ap.add_argument('participation',type=Path)
    args=ap.parse_args()
    print(json.dumps(study(args.pbp,args.participation),indent=2))
