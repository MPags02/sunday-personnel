from pathlib import Path
import json,statistics,random
from collections import Counter
here=Path(__file__).resolve().parent
receipts=here/'receipts'

def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))

def chosen(opening):
    return next(row for row in opening['options'] if row['name']==opening['chosen'])

for model in ('trial','continuity'):
    counts=Counter(); premiums=[]
    for before in read(receipts/'matched-markets.json'):
        original={(row['club'],row['role'],row['incumbent']):row for row in before['control']}
        counts['matched springs']+=1
        receipts_for_spring=before[model]
        assert len({chosen(row)['id']for row in receipts_for_spring})==len(receipts_for_spring)
        for opening in receipts_for_spring:
            staff=chosen(opening)
            assert staff['affordable'] and staff['offered']<=opening['budget_for_job']
            counts['hires']+=1
            counts['changed from ordinary hire']+=original.get((opening['club'],opening['role'],opening['incumbent']),{}).get('chosen')!=staff['name']
            premium=staff['offered']-min(p['offered']for p in opening['options'])
            if premium:
                assert opening['calls_plays'] and not opening['gm']
                premiums.append(premium)
    print(model,dict(counts),'paid above the available minimum',len(premiums),'median',statistics.median(premiums))

for path in sorted((receipts/'field').glob('*.json')):
    rows=read(path)
    assert len(rows)==17 and len({r['week']for r in rows})==17
    _, seed, year, club, *_ = path.stem.split('-')
    actual=read(receipts/'seasons'/f'{seed}-{year}-control-season.json')['clubs'][club]['following']['completed_season']
    assert (sum(r['actualFor'] for r in rows),sum(r['actualAgainst'] for r in rows)) == (actual['pointsFor'],actual['pointsAgainst'])
    rng=random.Random(8761)
    margin=lambda x:x['points']-x['allowed']
    diffs=[(margin(r['counterfactual'])-margin(r['original']))/r['draws']for r in rows]
    bs=sorted(statistics.mean(rng.choices(diffs,k=len(diffs)))for i in range(2000))
    print(path.name,rows[0]['staff'],'/',rows[0]['alternative'],round(statistics.mean(diffs),2),round(bs[50],2),round(bs[1949],2))
