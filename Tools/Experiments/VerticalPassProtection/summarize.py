"""Compare within-fixture changes and resample club-seasons with all four alternatives kept together."""
from argparse import ArgumentParser
from collections import Counter, defaultdict
import json
from pathlib import Path
from random import Random
from statistics import mean


def rate(line):
    dropbacks = line['dropbacks']
    return {
        'deepFirstReadsPer100Dropbacks': 100*line['firstLookDeep']/dropbacks,
        'twentyYardThrowsPer100Dropbacks': 100*line['twentyYardAttempts']/dropbacks,
        'pressuresPer100Dropbacks': 100*line['pressures']/dropbacks,
        'sacksPer100Dropbacks': 100*line['sacks']/dropbacks,
        'interceptionsPer100Dropbacks': 100*line['interceptions']/dropbacks,
        'twentyYardGainsPer100Dropbacks': 100*line['twentyYardGains']/dropbacks,
        'netPassingYardsPerAttemptIncludingSacks': (line['passYards']-line['lostOnSacks'])/(line['attempts']+line['sacks']),
        'teamPointsPerGame': line['points']/line['games'],
    }


def summarize(files):
    rows = [r for p in files for r in json.loads(p.read_bytes())]
    totals = defaultdict(Counter)
    clusters = defaultdict(list)
    by_team = {}
    for r in rows:
        cluster = (r['seed'],r['club'])
        assert len(r['replacements'])==2 and all(x['starterGrade']>x['reserveGrade'] for x in r['replacements'])
        arms = {name:rate(line) for name,line in r['alternatives'].items()}
        assert set(arms)=={'starters_short','starters_vertical','reserves_short','reserves_vertical'}
        for name, line in r['alternatives'].items():
            totals[name].update(line)
        delta = {}
        for stat in arms['starters_short']:
            normal = arms['starters_vertical'][stat]-arms['starters_short'][stat]
            reserves = arms['reserves_vertical'][stat]-arms['reserves_short'][stat]
            line_at_short = arms['reserves_short'][stat]-arms['starters_short'][stat]
            delta[stat]=(normal, reserves, reserves-normal, line_at_short)
        clusters[cluster].append(delta)
        by_team.setdefault(cluster,dict(club=r['clubName'], passers=set(), fixtures=0, grades=[]))
        team=by_team[cluster]
        team['passers'].add(r['qbName'])
        team['fixtures']+=1
        team['grades'] += [x['starterGrade']-x['reserveGrade'] for x in r['replacements']]
    labels=('verticalWithStarters','verticalWithReserves','additionalVerticalEffectWithReserves','reservesWithShortTendency')
    keys=list(clusters)
    random=Random(68441)
    samples=[random.choices(keys,k=len(keys)) for _ in range(2500)]
    effects={}
    for stat in next(iter(clusters.values()))[0]:
        data={key: tuple(mean(r[stat][i] for r in cases) for i in range(4)) for key,cases in clusters.items()}
        effects[stat]={}
        for i,label in enumerate(labels):
            dist=sorted(sum(data[k][i] for k in draw)/len(draw) for draw in samples)
            effects[stat][label]=dict(mean=round(mean(v[i] for v in data.values()),4),
                clubSeasonBootstrap95=[round(dist[int(len(dist)*p)],4) for p in (0.025,0.975)])
    teams = []
    for (seed,club),team in sorted(by_team.items()):
        teams.append(dict(seed=seed, id=club, club=team['club'], fixtures=team['fixtures'], passers=sorted(team['passers']),
                          meanGradeDropPerSubstitution=round(mean(team['grades']),2)))
    return dict(weeklyPairings=len(rows), clubSeasons=len(clusters), gamesPerAlternative=totals['starters_short']['games'],
        totalFullGameReplays=sum(v['games'] for v in totals.values()), teams=teams, rawTotals=dict(totals),
        pooledRates={k:{s:round(v,4) for s,v in rate(line).items()} for k,line in totals.items()},
        pairedEffectsGivingEachClubSeasonEqualWeight=effects)


if __name__ == '__main__':
    cli=ArgumentParser(description=__doc__)
    cli.add_argument('output',type=Path)
    cli.add_argument('weekly',nargs='+',type=Path)
    a=cli.parse_args()
    a.output.write_text(json.dumps(summarize(a.weekly),indent=2,ensure_ascii=False)+'\n',encoding='utf8')
