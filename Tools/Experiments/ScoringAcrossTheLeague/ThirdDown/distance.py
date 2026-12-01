"""Compare distance to gain and success within distance using actual marked late downs."""
from collections import Counter, defaultdict
import csv
import gzip
import hashlib
import json
from pathlib import Path
import sys

def distance(y):
    if y<=1:return '1 or less'
    if y<=3:return '2-3'
    if y<=6:return '4-6'
    if y<=10:return '7-10'
    return '11+'

def flag(row,key):
    return row[key] in ('1','1.0','TRUE')

def reference(path):
    all_plays={n:defaultdict(Counter) for n in ('third','fourth')}
    dates=set()
    with gzip.open(path,'rt',encoding='utf8') as f:
        for r in csv.DictReader(f):
            if r['season_type']!='REG': continue
            dates.add(r['game_id'])
            for down,number in [('third',3),('fourth',4)]:
                win=flag(r,down+'_down_converted')
                lost=flag(r,down+'_down_failed')
                if not (win or lost) or r['down'] not in (str(number),str(number)+'.0') or not r['ydstogo']:continue
                y=int(float(r['ydstogo']))
                stats=all_plays[down][distance(y)]
                stats['attempts']+=1
                stats['converted']+=win
                stats['yardsToGo']+=y
                stats['calledPass']+=flag(r,'qb_dropback')
                stats['completion']+=flag(r,'complete_pass')
                stats['completedShort']+=flag(r,'complete_pass') and not win
                stats['sack']+=flag(r,'sack')
                stats['interception']+=flag(r,'interception')
    assert len(dates)==272
    return all_plays

def collapse(seasons,key):
    result=defaultdict(Counter)
    for s in seasons:
        for k,v in s[key].items():result[k].update(v)
    return result

def evaluate(real,sim):
    totals=[sum(v['attempts'] for v in sample.values()) for sample in (real,sim)]
    wins=[sum(v['converted'] for v in sample.values()) for sample in (real,sim)]
    rows=[]
    weighted=0
    for key in ('1 or less','2-3','4-6','7-10','11+'):
        a,b=real[key],sim[key]
        reference=a['converted']/a['attempts']
        weighted+=b['attempts']*reference
        rows.append(dict(distance=key,nfl=dict(a),game=dict(b),
                         nflConversionPct=round(100*reference,2),
                         gameConversionPct=round(100*b['converted']/b['attempts'],2),
                         nflAttemptShare=round(a['attempts']/totals[0],4),gameAttemptShare=round(b['attempts']/totals[1],4)))
    return dict(nflAttempts=totals[0],nflConversions=wins[0],gameAttempts=totals[1],gameConversions=wins[1],
                nflOverallPct=round(100*wins[0]/totals[0],2),gameOverallPct=round(100*wins[1]/totals[1],2),
                nflRatesAppliedToGameDistanceMixPct=round(100*weighted/totals[1],2),distance=rows)

if __name__=='__main__':
    events,games,output=map(Path,sys.argv[1:])
    nfl=reference(events)
    seasons=json.loads(games.read_bytes())
    assert len(seasons)==24 and sum(r['games'] for r in seasons)==408
    report={key:evaluate(nfl[key],collapse(seasons,key)) for key in ('third','fourth')}
    report['officialDowns']={'third':[6874,2728],'fourth':[766,435],
                             'source':'https://www.nfl.com/stats/team-stats/offense/downs/2024/reg/all'}
    report['playData']={'games':272,'source':'https://github.com/nflverse/nflverse-data/releases/tag/pbp',
                        'sourceSHA256':hashlib.sha256(events.read_bytes()).hexdigest()}
    report['featuredGames']=408
    output.write_text(json.dumps(report,indent=2)+'\n',encoding='utf8')
    for n in ('third','fourth'):
        print(n,*(report[n][k] for k in ('nflAttempts','nflConversions','gameAttempts','gameConversions','nflOverallPct','gameOverallPct','nflRatesAppliedToGameDistanceMixPct')))
        for r in report[n]['distance']:print(r['distance'],r['nflConversionPct'],r['gameConversionPct'],r['nflAttemptShare'],r['gameAttemptShare'])
