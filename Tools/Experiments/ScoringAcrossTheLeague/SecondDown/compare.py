"""Compare clean second downs and their next scrimmage snap in completed regular seasons."""
import csv
import gzip
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
from statistics import median
import sys

def yes(r,key):
    return r.get(key) in ('1','1.0','TRUE')

def integer(value):
    return int(float(value)) if value not in ('','NA',None) else None

def real(path):
    snaps=[]
    previous=None
    games=set()
    with gzip.open(path,'rt',encoding='utf-8') as f:
        for r in csv.DictReader(f):
            if r['season_type']!='REG':continue
            game,offense=r['game_id'],r['posteam']
            games.add(game)
            down=integer(r['down'])
            if down is None or not offense or r['play_type'] in ('','no_play','extra_point'):continue
            distance=integer(r['ydstogo'])
            if previous:
                old,match,club,half=previous
                if game==match and club==offense and r['game_half']==half and down==3 and distance is not None:
                    old['followingDistance']=distance
            previous=None
            if down!=2 or r['play_type'] not in ('run','pass','qb_kneel','qb_spike') or yes(r,'penalty'):continue
            gain,field=integer(r['yards_gained']),integer(r['yardline_100'])
            if None in (gain,field,distance):continue
            kind=('sack' if yes(r,'sack') else 'interception' if yes(r,'interception') else
                  'completion' if yes(r,'complete_pass') else 'scramble' if yes(r,'qb_scramble') else
                  'kneel' if r['play_type']=='qb_kneel' else 'run' if r['play_type']=='run' else 'incompletion')
            snap=dict(distance=distance,gain=gain,field=100-field,kind=kind,air=integer(r['air_yards']),
                      first=yes(r,'first_down') or yes(r,'pass_touchdown') or yes(r,'rush_touchdown'),
                      turnover=yes(r,'interception') or yes(r,'fumble_lost'),followingDistance=None)
            snaps.append(snap)
            previous=snap,game,offense,r['game_half']
    assert len(games) in (271,272)
    return snaps,len(games)

def summary(snaps,games):
    groups=defaultdict(list)
    for s in snaps:
        if s.get('turnover'):continue
        d=s['distance']
        if 6<=d<=9 and s['kind'] in ('completion','incompletion','run','scramble','sack'):
            groups['second 6–9 • '+s['kind']].append(s)
        if 1<=d<=3 and s['kind'] in ('run','completion','incompletion','scramble','sack'):
            groups['second 1–3 • '+s['kind']].append(s)
        if 1<=d<=3 and s['kind']=='run':groups['second '+str(d)+' • run'].append(s)
        if s.get('followingDistance')==1:
            groups['next snap third-and-one • all'].append(s)
            groups['next snap third-and-one • '+s['kind']].append(s)
    result={}
    for label,items in sorted(groups.items()):
        landed=[s for s in items if s['kind']=='completion' and s.get('air') is not None and
                s['air']<=100-s['field']]
        geometry={}
        for text,group in [
            ('at or past the sticks',[s for s in landed if s['air']>=s['distance']]),
            ('1–3 short of the sticks',[s for s in landed if 1<=s['distance']-s['air']<=3]),
            ('4 or more short of the sticks',[s for s in landed if s['distance']-s['air']>=4])]:
            if group:
                geometry[text]=dict(catches=len(group),leftOne=sum(s['followingDistance']==1 if 'followingDistance' in s else False for s in group),
                                    converted=sum(s['first'] for s in group),medianYac=median(s['gain']-s['air'] for s in group),
                                    stoppedAtCatch=sum(s['gain']<=s['air'] for s in group))
        result[label]=dict(snaps=len(items),snapsPerGame=round(len(items)/games,4),converted=sum(s['first'] for s in items),
            gainedOneLessThanDistance=sum(s['gain']==s['distance']-1 and not s['first'] for s in items),
            nextThirdAndOne=sum(s.get('followingDistance')==1 for s in items),
            gradeByLandingPoint=geometry)
    return dict(games=games,allSecondDownSnaps=len(snaps),groups=result)

def show(record):
    for key in ('second 6–9 • completion','second 6–9 • incompletion','second 1–3 • run','next snap third-and-one • all'):
        r=record['groups'][key]
        print(key,r['snaps'],round(r['snapsPerGame'],2),round(100*r['converted']/r['snaps'],1),
              round(100*r['nextThirdAndOne']/r['snaps'],1))

if __name__=='__main__':
    known,fresh,nfl_folder,out=map(Path,sys.argv[1:])
    prior=json.loads(known.read_bytes());holdout=json.loads(fresh.read_bytes())
    report={'shippedSame24Jobs':summary(prior,408),'shipped12NewJobs':summary(holdout,204),
            'shippedAll':summary(prior+holdout,612),'nfl':{}}
    all_nfl=[]
    games=0
    for year in range(2021,2026):
        p=nfl_folder/f'play_by_play_{year}.csv.gz'
        rows,n=real(p);all_nfl.extend(rows);games+=n
        report['nfl'][year]=summary(rows,n)
        report['nfl'][year]['sourceSHA256']=hashlib.sha256(p.read_bytes()).hexdigest()
    report['nflAll']=summary(all_nfl,games)
    show(report['shippedAll']);show(report['nflAll'])
    out.write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n',encoding='utf8')
