"""Compare each filed two-year estimate to the matching skill after that player's second season."""
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import median
import sys


def summarize(dirs):
    classes=[]
    attributes=defaultdict(Counter)
    pairs=defaultdict(list)
    total=Counter()
    line_work=defaultdict(list)
    for directory in dirs:
        notes=json.loads((directory/'scored.json').read_bytes())
        cohort=json.loads((directory/'cohort.json').read_bytes())['players']
        assert len(cohort)==224
        for player in cohort:
            if player['position'] not in ('C', 'OG', 'OT') or any(s['skills'] is None for s in player['springs']):
                continue
            snaps=sum(s['positionSnaps'] for s in player['springs'])
            group='under100' if snaps<100 else '100to999' if snaps<1000 else '1000orMore'
            line_work[group].append(player['springs'][1]['skills']['technique']-player['entrySkills']['technique'])
        rows=notes['measurements']
        categories=Counter(r['result'] for r in rows)
        total.update(categories)
        names=set()
        for row in rows:
            name=row['name']
            names.add(name)
            attributes[row['attribute']][row['result']]+=1
            pairs[row['position'],row['skill'],row['outlook']].append(
                {k:row[k] for k in ('name','rank','entry','afterTwoSeasons','change','seasonPositionSnaps')} | {'seed':notes['seed']})
        classes.append(dict(seed=notes['seed'],classDrafted=len(cohort),scouted=notes['scouted'],
                            matchedPlayers=len(names),unobserved=notes['unobserved'],results=categories))
    valid=[(key,data) for key,data in pairs.items() if len(data)>=2 and any(r['change']>0 for r in data)]
    key,data=max(valid,key=lambda v:max(r['change'] for r in v[1])-min(r['change'] for r in v[1]))
    order=sorted(data,key=lambda r:(r['change'],r['seed'],r['name']))
    linemen={key:dict(players=len(data),medianTechniqueChange=round(median(data),2),
                      observedExtent=[round(min(data),2),round(max(data),2)]) for key,data in line_work.items()}
    return dict(classes=classes,individualSkillOutcomes=total,byUnderlyingSkill=attributes,
                twoSeasonRosteredLinemanTechniqueByPositionSnaps=linemen,
                contrastingPlayersWithTheSameForecast=dict(position=key[0],skill=key[1],forecast=key[2],
                    selection='Largest difference in observed growth among pairs sharing position, reported skill and projected range',
                    observations=[order[0],order[-1]]))


if __name__=='__main__':
    paths=[Path(v) for v in sys.argv[1:]]
    value=summarize(paths[1:])
    paths[0].write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n',encoding='utf8')
    print(json.dumps(value,ensure_ascii=False))
