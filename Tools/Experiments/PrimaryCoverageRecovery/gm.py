"""Reopen 17 games and reconcile every breakup from the GM's gamebook to career stats."""
import argparse
from collections import Counter
import json
from pathlib import Path
import runpy
import shutil

root = Path(__file__).resolve().parents[3]
tools = runpy.run_path(str(root / 'Windows/test-offer-comparison.py'))
engine, read = tools['engine'], tools['read_career']

def play(binary, folder, seed, promote, opening=None):
    folder.mkdir()
    weeks, examples, changes = set(), {}, Counter()
    season = Counter()
    with engine(binary, folder) as send:
        if opening:
            identity = opening.stem
            save = folder / opening.name
            shutil.copy2(opening,save)
            send('load',key=identity)
        else:
            offers = send('new', seed=seed)
            identity = offers['careerID']
            save = folder / (identity + '.career')
            send('job',key=offers['rows'][0]['key'])
        checkpoint = folder / 'week-one'
        checkpoint.mkdir()
        shutil.copy2(save,checkpoint/save.name)
        opened = read(save, include_history=False)
        club = opened['userClub']
        people = {str(p['id']):p for team in opened['clubs'] for p in team['players']}
        corners = [row for row in send('view',screen='Roster')['rows'] if people[row['key']]['position'] == 'CB']
        selected = corners[1]
        if promote: send('raise',screen='Roster',key=selected['key'])
        for _ in range(18):
            send('week')
            book = read(save,include_history=False).get('latestGame')
            if not book: continue
            date = book['playedFixture']['scheduled']['week']
            if date in weeks: continue
            weeks.add(date)
            credited = Counter()
            for event in book['events']:
                p = event.get('pass') or {}
                credited_id = p.get('breakupByID')
                if event['kind'] != 'incompletion' or credited_id is None: continue
                credited[str(credited_id)] += 1
                if club != event['offenseID']: season[str(credited_id)] += 1
                air = p.get('targetAirYards')
                if p.get('bracket') or p.get('screen') or air is None or not 10 <= air < 100-event['spot']: continue
                second = p.get('secondRead') or {}
                marker, open_read = event.get('coverID'), p.get('separated')
                if second.get('targeted'):
                    marker, open_read = second['defenderID'], second.get('open')
                elif event.get('firstReadID') != event.get('targetID'): continue
                if not open_read or credited_id != marker or p.get('catchPointDefenderID') != marker: continue
                kind = 'interception attempt' if p.get('interceptionAttemptID') == marker else 'direct breakup'
                changes[kind] += 1
                if kind not in examples:
                    key = str(marker)
                    defense = book['awayID'] if event['offenseID'] == book['homeID'] else book['homeID']
                    film = send('view', screen=f"Box/{defense}/player/{key}")
                    snap = next(row for row in film['rows'] if row['key'] == str(event['id']))
                    examples[kind] = dict(week=date, name=people[key]['name'], target=people[str(event['targetID'])]['name'], airYards=air, snap=snap['cells'], detail=snap.get('detail'), chart=snap.get('snapChart'))
            assert all((line.get('passBreakups') or 0) == credited[key] for key,line in book['players'].items())
        assert len(weeks) == 17
        send('seasonEnd')
        send('load',key=identity)
        end = read(save)
        filed = end['teamStatistics'][str(club)]
        assert all((filed[k].get('passBreakups') or 0) == v for k,v in season.items())
        for k,line in filed.items():
            assert (line.get('passBreakups') or 0) == season[k]
            if season[k]:
                archive = next(s for s in end['playerHistory'][k] if s['year'] == end['year'])
                assert (archive['line'].get('passBreakups') or 0) == (end['statistics'][k].get('passBreakups') or 0)
    result = dict(seed=seed,club=opened['clubs'][club]['name'],corner=selected['cells'],promoted=promote,
                  games=len(weeks),totalClubBreakups=sum(season.values()),selectedCornerBreakups=season[selected['key']],
                  types=dict(changes),examples=examples)
    (folder/'results.json').write_text(json.dumps(result,indent=2,ensure_ascii=False)+'\n',encoding='utf8')
    print(seed,result['club'],dict(changes),flush=True)

if __name__ == '__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('binary',type=Path)
    cli.add_argument('folder',type=Path)
    cli.add_argument('seed',type=int)
    cli.add_argument('--promote',action='store_true')
    cli.add_argument('--opening',type=Path,help='Replay a copy of the already accepted Week 1 job')
    a=cli.parse_args()
    play(a.binary.resolve(),a.folder.resolve(),a.seed,a.promote,a.opening)
