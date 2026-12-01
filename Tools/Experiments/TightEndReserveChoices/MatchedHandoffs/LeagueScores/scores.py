"""Compare every scheduled game in matched careers written by main.swift."""
from collections import defaultdict
from hashlib import sha256
import json
from math import sqrt
from pathlib import Path
from statistics import mean, stdev
import sys

def read(file):
    with Path(file).open(encoding='utf-8') as stream:
        return [json.loads(line) for line in stream]

def totals(league):
    games = league['games']
    scores = [(g['homeScore'], g['awayScore']) for g in games]
    featured = [g['homeScore'] if g['home']==league['club'] else g['awayScore']
                for g in games if league['club'] in (g['home'],g['away'])]
    assert len(scores)==272 and len(featured)==17
    return dict(games=len(scores),points=sum(h+a for h,a in scores),
                shutouts=sum((h==0)+(a==0) for h,a in scores),
                fortyPlus=sum((h>=40)+(a>=40) for h,a in scores),
                withinEight=sum(abs(h-a)<=8 for h,a in scores),
                ties=sum(h==a for h,a in scores),selectedClubPoints=sum(featured))

def corpus(rows):
    result = {}
    for arm in ('prior','proposed'):
        total = {k:sum(r[arm][k] for r in rows) for k in rows[0][arm]}
        total['pointsPerTeamGame'] = round(total['points']/(total['games']*2),4)
        result[arm] = total
    groups = defaultdict(list)
    for row in rows:
        groups[row['seed']].append((row['proposed']['points']-row['prior']['points']) / 544)
    pooled = [mean(v) for v in groups.values()]
    # Each league generation seed has equal weight here, even when a different job
    # was taken in the same generated league. The interval describes seed variation.
    average = mean(pooled)
    se = stdev(pooled)/sqrt(len(pooled))
    result.update(careers=len(rows),distinctSeeds=len(pooled),
                  meanDeltaPerSeed=round(average,4),standardErrorAcrossSeeds=round(se,4),
                  normalApprox95=[round(average-1.96*se,4),round(average+1.96*se,4)])
    return result

def evaluate(released, trial):
    assert len(released)==len(trial)==80
    rows = []
    phases = defaultdict(lambda: [0,0,0])
    for i,(a,b) in enumerate(zip(released,trial)):
        assert all(a[k]==b[k] for k in ('seed','club','interview'))
        changed = 0
        for old,new in zip(a['games'],b['games']):
            assert all(old[k]==new[k] for k in ('id','week','home','away'))
            changed += any(old[k]!=new[k] for k in ('homeScore','awayScore'))
            block = phases[str((old['week']-1)//6+1)]
            block[0]+=1
            block[1]+=old['homeScore']+old['awayScore']
            block[2]+=new['homeScore']+new['awayScore']
        rows.append(dict(seed=a['seed'],interview=a['interview'],club=a['club'],fresh=i>=32,
                         changedFinalScores=changed,prior=totals(a),proposed=totals(b)))
    return dict(allLeagues=corpus(rows),previouslyObserved=corpus(rows[:32]),freshLeagues=corpus(rows[32:]),
                sixWeekPeriods={k:dict(games=v[0],priorPoints=v[1],proposedPoints=v[2]) for k,v in phases.items()},
                sourceStandings=dict(year=2024,points=12464,teamGames=544,pointsPerTeamGame=round(12464/544,4),
                    url='https://www.nfl.com/standings/league/2024/REG'),leagues=rows)

if __name__=='__main__':
    before, after, output = map(Path,sys.argv[1:])
    report = evaluate(read(before),read(after))
    report['rawScheduleSHA256'] = {k:sha256(p.read_bytes()).hexdigest() for k,p in [('prior',before),('proposed',after)]}
    output.write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:report[k] for k in ('allLeagues','freshLeagues','sixWeekPeriods')},indent=2))
