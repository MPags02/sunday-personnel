"""Summarize regular-season team production and separately chart the featured games."""
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys

def summarize(leagues):
    assert len(leagues)==24
    club_seasons=[c for season in leagues for c in season['clubs']]
    assert len(club_seasons)==24*32
    totals=Counter()
    for c in club_seasons:
        totals.update({key: value for key, value in c.items() if key not in ('club', 'clubID', 'openingOffenseGradeSum')})
    team_games=17*len(club_seasons)
    def opportunities(key):
        result=Counter()
        for league in leagues:result.update(league[key])
        return dict(result)
    ordered=sorted(c['points'] for c in club_seasons)
    return dict(leagues=len(leagues),clubSeasons=len(club_seasons),teamGames=team_games,fixtures=team_games//2,
                regularSeasonTotals=dict(totals),perTeamGame={k:round(v/team_games,4) for k,v in totals.items()},
                sackPct=round(100*totals['sacks']/(totals['sacks']+totals['attempts']),3),
                rushYardsPerCarry=round(totals['rushYards']/totals['carries'],3),
                seasonPoints=dict(minimum=ordered[0],below200=sum(v<200 for v in ordered),below236=sum(v<236 for v in ordered),
                                  tenthPercentile=ordered[len(ordered)//10],
                                  median=(ordered[len(ordered)//2-1]+ordered[len(ordered)//2])/2,
                                  ninetiethPercentile=ordered[9*len(ordered)//10],maximum=ordered[-1]),
                featuredGames=sum(s['featuredGames'] for s in leagues),
                featuredPossessions=opportunities('featuredDrives'),
                possessionsStartingAtOwn20OrDeeper=opportunities('featuredDrivesStartingInsideTwenty'),
                possessionsWithASnapInsideOpponent20=opportunities('featuredDrivesSnappingInRedZone'))

def read(p):return json.loads(Path(p).read_bytes())
if __name__=='__main__':
    old,new,official=map(read,sys.argv[1:4])
    assert [x['seed'] for x in old]==[x['seed'] for x in new]
    result={'publicStartingGame':summarize(old),'sixPersonnelChanges':summarize(new),'official':official}
    result['rawSourceSHA256']={label:hashlib.sha256(Path(path).read_bytes()).hexdigest()
                               for label,path in zip(('publicStartingGame','sixPersonnelChanges'),sys.argv[1:3])}
    nfl=official['standings'][2]
    assert nfl['year']==2024
    counts={k:v for section in ('passing','rushing','kicking','punting') for k,v in official[section]['counts'].items()}
    result['nfl2024PerTeamGame']={k:round(v/nfl['teamGames'],4) for k,v in counts.items()}
    result['nfl2024PerTeamGame']['points']=nfl['pointsPerTeamGame']
    result['nfl2024SackPct']=round(100*counts['sacks']/(counts['sacks']+counts['attempts']),3)
    Path(sys.argv[4]).write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
    for k in ('points','passTD','rushTD','fg','fgAttempts','punts','attempts','sacks','interceptions','carries'):
        print(k,*[result[x]['perTeamGame'][k] for x in ('publicStartingGame','sixPersonnelChanges')],result['nfl2024PerTeamGame'][k])
    print(result['publicStartingGame']['seasonPoints'],result['publicStartingGame']['featuredPossessions'])
