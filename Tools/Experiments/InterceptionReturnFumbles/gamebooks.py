"""Count credited interception-return fumbles by the original interceptor in NFL play-by-play."""
import argparse
from collections import Counter
import csv
import gzip
import json
from pathlib import Path


def survey(directory):
    seasons={}
    plays=[]
    ambiguous=[]
    for year in range(2021,2026):
        counts=Counter()
        with gzip.open(directory/f'play_by_play_{year}.csv.gz','rt',encoding='utf-8-sig') as file:
            for p in csv.DictReader(file):
                if p['season_type']!='REG' or p['interception']!='1' or p['two_point_attempt']=='1' or p['play_type']=='no_play':
                    continue
                counts['interceptions']+=1
                if p['penalty']!='1':counts['interceptionsWithoutPenalty']+=1
                if p['fumble']!='1':continue
                counts['interceptionsWithAnyFumble']+=1
                pick=p['interception_player_id']
                candidates=[i for i in ('1','2') if pick and p[f'fumbled_{i}_player_id']==pick and p[f'fumbled_{i}_team']==p['defteam']]
                if not candidates:
                    ambiguous.append(dict(game=p['game_id'],play=p['play_id'],interceptor=p['interception_player_name'],
                                          fumbler=p['fumbled_1_player_name'],secondFumbler=p['fumbled_2_player_name']))
                    continue
                assert len(candidates)==1
                idx=candidates[0]
                recovering=p[f'fumble_recovery_{idx}_team']
                outcome='throwingClubRecovered' if recovering==p['posteam'] else 'interceptingClubRecovered' if recovering==p['defteam'] else 'recoveryUnspecified'
                if outcome=='recoveryUnspecified' and p['fumble_out_of_bounds']=='1' and p['fumble_lost']=='0':
                    outcome='outOfBoundsPossessionRetained'
                counts['interceptorFumbles']+=1
                counts[outcome]+=1
                if p['penalty']!='1':counts['interceptorFumblesWithoutPenalty']+=1
                forced=[p[f'forced_fumble_player_{n}_player_name'] for n in ('1','2') if p[f'forced_fumble_player_{n}_team']==p['posteam']]
                if forced:counts['namedOriginalOffenseForcedFumble']+=1
                plays.append(dict(game=p['game_id'],play=int(p['play_id']),season=year,interceptor=p['interception_player_name'],
                                  throwingClub=p['posteam'],interceptingClub=p['defteam'],quarter=int(p['qtr']),clock=p['time'],
                                  forcer=forced,outcome=outcome,recovery=p[f'fumble_recovery_{idx}_player_name'],
                                  creditedReturnYards=p['return_yards'],penalty=p['penalty']=='1'))
        seasons[year]=counts
    totals=sum(seasons.values(),Counter())
    assert totals['interceptorFumbles']==len(plays)
    assert totals['interceptionsWithAnyFumble']==len(plays)+len(ambiguous)
    return dict(bySeason=seasons,totals=totals,matchedInterceptorFumbles=plays,otherOrUnmatchedFumbles=ambiguous)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory',type=Path)
    parser.add_argument('output',type=Path)
    args=parser.parse_args()
    result=survey(args.directory)
    args.output.write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
    print(result['totals'])
