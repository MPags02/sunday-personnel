"""Follow productive fourth-year quarterbacks and backs through two subsequent opening-day rosters."""
from argparse import ArgumentParser
from pathlib import Path
import hashlib
import json
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from audit_simulation import advance_offseason, audit, read_career
from replay_tight_end_careers import session


def record_opening(career):
    market = career['market']
    players = {}
    for club in career['clubs']:
        for player in club['players']:
            if player['position'] not in ('QB', 'RB'):
                continue
            key = str(player['id'])
            deal = market['contracts'].get(key, {})
            players[key] = dict(job='Active', club=club['name'], age=player['age'], weeksOut=player.get('weeksOut',0),
                                salaries=deal.get('salaries', []))
    for player in market['freeAgents']:
        if player['position'] in ('QB', 'RB'):
            key = str(player['id'])
            assert key not in players
            players[key] = dict(job='Free agent', age=player['age'], weeksOut=player.get('weeksOut',0))
    return players


def write(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n', encoding='utf8')


def study(exe, opening, folder, seasons):
    folder.mkdir(parents=True, exist_ok=True)
    save = folder/opening.name
    if save.exists():
        if save.read_bytes() != opening.read_bytes():
            raise ValueError('This directory already contains a played career. Choose a fresh directory.')
    else:
        shutil.copyfile(opening, save)
    rosters = {}
    with session(exe, folder, save.stem) as send:
        for i in range(seasons):
            start = read_career(save, include_history=False)
            year = start['year']
            assert start['week'] == 1 and start['market']['phase'].casefold() == 'season'
            rosters[year] = record_opening(start)
            send('seasonEnd')
            send('load', key=save.stem)
            print('Completed', year, flush=True)
            if i+1 < seasons:
                advance_offseason(send, save.stem, year)
    audited = audit(read_career(save))
    result = {'inputSha256': hashlib.sha256(opening.read_bytes()).hexdigest(), 'numSeasons': seasons}
    for key in ['quarterbacks_after_a_4000_yard_fourth_season','running_backs_after_a_1000_yard_fourth_season']:
        cohort = audited[key]
        for player, record in cohort['players'].items():
            entry = record['draft_year']
            record['openingDay'] = {str(y): rosters[y].get(str(player), {'job':'Outside active roster and free-agent pool'})
                                    for y in (entry+3, entry+4, entry+5)}
        result[key] = cohort
    write(folder/'employment.json', result)


if __name__ == '__main__':
    cli = ArgumentParser(description=__doc__)
    cli.add_argument('engine', type=Path)
    cli.add_argument('folder', type=Path)
    choice = cli.add_mutually_exclusive_group(required=True)
    choice.add_argument('--new', type=int)
    choice.add_argument('--opening', type=Path)
    cli.add_argument('--seasons', type=int, default=12)
    args = cli.parse_args()
    if args.new is not None:
        args.folder.mkdir(parents=True, exist_ok=False)
        with session(args.engine.resolve(),args.folder.resolve()) as send:
            offers = send('new',seed=args.new)
            send('job',key=offers['rows'][0]['key'])
            print(offers['rows'][0]['cells'][0],flush=True)
    else:
        study(args.engine.resolve(), args.opening.resolve(), args.folder.resolve(), args.seasons)
