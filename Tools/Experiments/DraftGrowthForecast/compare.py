"""Compare forecasts derived from older classes with two-year outcomes in three unseen classes."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import mean, median, quantiles

TRAIN=(621157,621269,621383)
HELD_OUT=(735283,735397,735511)
SKILLS=('power','speed','technique','awareness','hands','stamina')
FAMILIES={'QB':'QB','RB':'RB','WR':'WR','TE':'TE','C':'OL','OG':'OL','OT':'OL',
          'DT':'DL','EDGE':'DL','LB':'LB','CB':'DB','S':'DB','K':'Specialist','P':'Specialist'}


def cohort(root,seeds):
    players=[]
    statuses=Counter()
    for seed in seeds:
        doc=json.loads((root/str(seed)/'cohort.json').read_bytes())
        assert doc['seed']==seed and len(doc['players'])==224
        for row in doc['players']:
            status=tuple(s['status'] for s in row['springs'])
            statuses['/'.join(status)]+=1
            if status!=('activeOrAvailable','activeOrAvailable'):
                continue
            players.append(dict(row,seed=seed))
    return players,dict(statuses)


def change(row,skill):
    return row['springs'][1]['skills'][skill]-row['entrySkills'][skill]


def groups(row, model):
    family=FAMILIES[row['position']]
    if model=='league':return [('league',)]
    if model=='position':return [(family,),('league',)]
    if model=='publicDraftInformation':
        rank='top64' if row['publicRank']<=64 else 'later'
        age='22orUnder' if row['age']<=22 else 'older'
        return [(family,rank,age),(family,rank),(family,),('league',)]
    # Diagnostic using information that becomes available only AFTER the draft.
    snaps=sum(s['positionSnaps'] for s in row['springs'])
    work='under100' if snaps<100 else '100to799' if snaps<800 else '800plus'
    return [(family,work),(family,),('league',)]


def forecast(training,held,model,*,outcome=change,grouping=groups):
    by_group=defaultdict(list)
    for row in training:
        for key in grouping(row,model):by_group[key].append(row)
    summaries={}
    for key,players in by_group.items():
        if len(players)<20:continue
        for skill in SKILLS:
            values=[outcome(row,skill) for row in players]
            bounds=quantiles(values,n=5,method='inclusive')
            summaries[key,skill]=(bounds[0],median(values),bounds[-1])
    scored=defaultdict(list)
    for row in held:
        for skill in SKILLS:
            low,central,high=next(summaries[key,skill] for key in grouping(row,model) if (key,skill) in summaries)
            value=outcome(row,skill)
            scored[skill].append((row['seed'],abs(value-central),int(low<=value<=high),high-low))

    def summarize(rows):
        return dict(n=len(rows),medianPredictionMAE=round(mean(r[1] for r in rows),3),
                    insideMiddle60Percent=round(mean(r[2] for r in rows),3),
                    averageWidth=round(mean(r[3] for r in rows),3))
    flat=[r for rows in scored.values() for r in rows]
    return dict(allSkills=summarize(flat),bySkill={k:summarize(v) for k,v in scored.items()},
                byClass={s:summarize([r for r in flat if r[0]==s]) for s in HELD_OUT})


def main(root,output):
    train,train_status=cohort(root,TRAIN)
    held,held_status=cohort(root,HELD_OUT)
    models={m:forecast(train,held,m) for m in ('league','position','publicDraftInformation','actualFutureWorkDiagnostic')}
    examples=[]
    for seed in HELD_OUT:
        later=[p for p in held if p['seed']==seed and p['position']=='OT' and p['draftSlot']>96]
        p=min(later,key=lambda x:x['draftSlot'])
        examples.append(dict(seed=seed,name=p['name'],draftSlot=p['draftSlot'],age=p['age'],publicRank=p['publicRank'],
            positionSnapsInEachSeason=[s['positionSnaps'] for s in p['springs']],
            observedChanges={k:round(change(p,k),2) for k in SKILLS}))
    held_work={}
    for group,selection in [('all',held),('offensiveLine',[p for p in held if FAMILIES[p['position']]=='OL'])]:
        held_work[group]={}
        for label,lo,hi in [('under100',0,100),('100to799',100,800),('800plus',800,float('inf'))]:
            players=[p for p in selection if lo<=sum(s['positionSnaps'] for s in p['springs'])<hi]
            held_work[group][label]=dict(players=len(players),medianTwoYearChanges={
                k:round(median(change(p,k) for p in players),2) for k in SKILLS})
    out=dict(trainingSeeds=TRAIN,heldOutSeeds=HELD_OUT,trainingStatus=train_status,heldOutStatus=held_status,
             forecasts=models,observedWorkInHeldOutCareers=held_work,firstTackleTakenAfterPick96InEachHeldOutDraft=examples)
    output.write_text(json.dumps(out,indent=2,ensure_ascii=False)+'\n',encoding='utf8')
    for model,result in models.items():print(model,result['allSkills'])


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('cohort_directory',type=Path)
    parser.add_argument('output',type=Path)
    args=parser.parse_args()
    main(args.cohort_directory,args.output)
