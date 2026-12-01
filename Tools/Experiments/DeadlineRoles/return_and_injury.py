"""Play a cleared reserve and new injuries together on the Magnolia deadline week."""
import argparse
from pathlib import Path
import shutil
import sys

from replay import fork, read_career, session
from replay_weekly_injuries import find_row, names


def run(engine, source, out, candidate):
    state, save = fork(source,out)
    with session(engine,out,state['id']) as send:
        roster = send('view',screen='Roster')
        back = find_row(roster,'Tariq Powell')
        assert any(a['code'] == 'ir' for a in back['actions'])
        send('ir',key=back['key'],screen='Roster')
        send('week')
    with session(engine,out,state['id']) as send:
        office = send('view',screen='Office')
        labels = [a['title'] for a in office['actions']]
        print('Week 9 Office',labels,flush=True)
        assert labels[0].startswith('Tariq Powell cleared') and any('Trade deadline' in label for label in labels)
        if candidate:
            assert set(names(send)[1]) == {'Jeremiah Rollins','Raymond Benton'}
        shutil.copyfile(save,out/'three-decisions-week-nine.career')
        reserves = send('view',screen='Reserves')
        cleared = next(r for r in reserves['rows'] if r['key'] == back['key'])
        action = next(a for a in cleared['actions'] if a['code'] == 'activate')
        send(action['code'],key=back['key'],screen='Reserves')
        office = send('view',screen='Office')
        assert not any('Powell cleared' in a['title'] for a in office['actions'])
        assert find_row(send('view',screen='Roster'),'Tariq Powell')
        if candidate:
            assert set(names(send)[1]) == {'Jeremiah Rollins','Raymond Benton'}
        print('Powell activated; still-pending unrelated injuries checked',flush=True)


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf8')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('engine',type=Path)
    parser.add_argument('source',type=Path)
    parser.add_argument('out',type=Path)
    parser.add_argument('--candidate',action='store_true')
    args = parser.parse_args()
    run(args.engine.resolve(),args.source.resolve(),args.out.resolve(),args.candidate)
