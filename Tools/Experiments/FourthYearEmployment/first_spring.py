"""Keep the real first six bidding rounds after one qualifying quarterback's rookie contract."""
from argparse import ArgumentParser
from pathlib import Path
import json
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from audit_simulation import advance_offseason, read_career
from replay_tight_end_careers import session


def replay(engine, original, folder, last_year, player_name):
    folder.mkdir(parents=True, exist_ok=False)
    save = folder / original.name
    shutil.copyfile(original, save)
    decisions = []
    with session(engine, folder, save.stem) as send:
        opening = read_career(save, include_history=False)
        for year in range(opening['year'], last_year + 1):
            send('seasonEnd')
            send('load', key=save.stem)
            if year < last_year:
                advance_offseason(send, save.stem, year)
        prior = read_career(save, include_history=False)
        club, player = next((c,p) for c in prior['clubs'] for p in c['players'] if p['name'] == player_name and p['position'] == 'QB')
        player_id = str(player['id'])
        line = prior['statistics'][player_id]
        assert line['passYards'] >= 4000
        shutil.copyfile(save, folder / 'before-retention.career')
        review = send('retention')
        if not review.get('phase'):
            send('job', key=review['rows'][0]['key'])
        send('freeAgency')
        for round_number in range(7):
            if round_number:
                send('resolve')
            current = read_career(save, include_history=False)
            m = current['market']
            employer = next((c for c in current['clubs'] if any(str(a['id']) == player_id for a in c['players'])), None)
            available = any(str(a['id']) == player_id for a in m['freeAgents'])
            assert bool(employer) != available
            decisions.append(dict(completedRound=round_number, employer=employer and employer['name'],
                                  available=available, agreement=m['contracts'].get(player_id)))
            shutil.copyfile(save, folder / f'after-{round_number}-rounds.career')
        result = dict(player=player_name, id=player_id, originalClub=club['name'], year=last_year,
                      passYards=line['passYards'], attempts=line['attempts'], spring=decisions)
        (folder / 'first-market.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf8')
    return result


if __name__ == '__main__':
    args = ArgumentParser(description=__doc__)
    for name in ('engine','opening','folder'):
        args.add_argument(name,type=Path)
    args.add_argument('year',type=int)
    args.add_argument('player')
    a = args.parse_args()
    print(json.dumps(replay(a.engine.resolve(), a.opening.resolve(), a.folder.resolve(), a.year, a.player)))
