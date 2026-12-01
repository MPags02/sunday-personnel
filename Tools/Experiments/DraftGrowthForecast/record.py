"""Follow one full draft class across two seasons on the ordinary Windows career path."""
import argparse
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'Tools/Experiments/ThreeSpringRoles'))
from cohort import engine, read_career, spring


def players_by_id(career):
    players = {p['id']: p for club in career['clubs'] for p in club['players']}
    players.update({p['id']: p for p in career['market']['freeAgents']})
    reserves = career['market'].get('reserves') or {}
    for roster in ('injured', 'practice'):
        players.update({p['id']:p for group in reserves.get(roster, {}).values() for p in group})
    players.update({row['athlete']['id']:row['athlete'] for row in reserves.get('waivers', [])})
    return players


def select_job(send, office):
    if not office.get('phase'):
        send('job', key=office['rows'][0]['key'])


def record(executable, output, seed, offer):
    directory = output / str(seed)
    directory.mkdir(parents=True)
    with engine(executable.resolve(), directory.resolve()) as send:
        office = send('new', seed=seed)
        cid = office['careerID']
        save = directory / (cid + '.career')
        send('job', key=office['rows'][offer]['key'])
        send('seasonEnd')
        select_job(send, send('retention'))
        spring(send)
        send('load', key=cid)
        opening = read_career(save, include_history=False)
        assert opening['week'] == 1
        year = opening['year']
        rows = {}
        for file in opening['draftArchive'].values():
            if file.get('collegeClassYear') != year or file.get('draftSlot') is None:
                continue
            player = file['athlete']
            rows[player['id']] = {
                'name': player['name'], 'age': player['age'], 'position': player['position'],
                'draftSlot': file['draftSlot'], 'publicRank': file['publicRank'],
                'collegeSnaps': file['collegeSnaps'], 'entrySkills': player['skills'], 'springs': [],
            }
        assert len(rows) >= 220 and len({p['draftSlot'] for p in rows.values()}) == len(rows)
        for season in (year, year + 1):
            send('seasonEnd')
            office = send('retention')
            send('load', key=cid)
            career = read_career(save)
            assert career['week'] == 23 and career['year'] == season
            active = players_by_id(career)
            retirees = {r['athlete']['id']: r['athlete'] for r in career.get('retirees', [])}
            for pid, row in rows.items():
                player = active.get(pid) or retirees.get(pid)
                line = next((s['line'] for s in career['playerHistory'].get(str(pid), []) if s['year'] == season), {})
                row['springs'].append({
                    'status': 'activeOrAvailable' if pid in active else 'retired' if pid in retirees else 'absent',
                    'skills': player['skills'] if player else None, 'snaps': line.get('snaps', 0),
                    'positionSnaps': sum(count for role,count in line.get('schemeSnaps', {}).items()
                                         if role.startswith(('defense/', 'offense/'))),
                })
            print(f'{seed}: followed {len(rows)} drafted players through {season}', flush=True)
            if season == year:
                select_job(send, office)
                spring(send)
                send('load', key=cid)
    (directory / 'cohort.json').write_text(json.dumps({'seed':seed,'offer':offer,'draftYear':year,
        'players':list(rows.values())},ensure_ascii=False)+'\n',encoding='utf8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('engine', type=Path)
    parser.add_argument('directory', type=Path)
    parser.add_argument('seed', type=int)
    parser.add_argument('offer', type=int, choices=(0,1,2))
    args = parser.parse_args()
    record(args.engine, args.directory, args.seed, args.offer)
