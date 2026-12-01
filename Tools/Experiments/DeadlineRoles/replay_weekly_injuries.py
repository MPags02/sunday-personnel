"""Follow the same starting injuries through single steps, sim-ahead, chart changes and rehab."""
import argparse
from pathlib import Path
import sys

from replay import fork, read_career, session


def find_row(page, player):
    return next(r for r in page['rows'] if r['cells'][0] == player)


def notice(page):
    actions = [a for a in page['actions'] if a.get('option') == 'New starter injuries' or
               (a.get('option') == 'Roster' and a.get('focusKey') and ' · Out ' in a['title'])]
    assert len(actions) <= 1
    return actions[0] if actions else None


def names(send):
    office = send('view', screen='Office')
    action = notice(office)
    if action is None:
        return None, []
    if action['option'] == 'Roster':
        roster = send('view', screen='Roster')
        player = next(r for r in roster['rows'] if r['key'] == action['focusKey'])
        return action, [player['cells'][0]]
    players = send('view', screen=action['option'])['rows']
    assert all(any(a['code'] == 'focus' and a['option'] == 'Roster' for a in r['actions']) for r in players)
    return action, [p['cells'][0] for p in players]


def run(engine, source, out, calendar, multiple):
    original, save = fork(source, out)
    club = original['userClub']
    with session(engine, out, original['id']) as send:
        if calendar:
            send('advanceCalendar', option=str(original['week'] + 1))
        else:
            send('week')
    with session(engine, out, original['id']) as send:
        expected = ['Jeremiah Rollins', 'Raymond Benton'] if multiple else ['Taylor Abbott']
        office = send('view', screen='Office')
        action, people = names(send)
        assert sorted(people) == sorted(expected)
        assert all(not any(p in str(r['cells']) for p in expected) for r in office['rows'] if r['cells'][0] == 'Calendar stopped')
        assert any(a['code'] == 'week' for a in office['actions'])
        print('calendar' if calendar else 'weekly', action['title'], people, office['subtitle'], flush=True)
        roster = send('view', screen='Roster')
        if multiple:
            # Preserve the same bye on one branch and make real reserve decisions on the other.
            if calendar:
                for index, player in enumerate(expected):
                    row = find_row(roster, player)
                    assert any(a['code'] == 'ir' for a in row['actions'])
                    send('ir', key=row['key'], screen='Roster')
                    updated, active = names(send)
                    assert active == expected[index + 1:]
                    print('Placed on IR', player, 'remaining', updated['title'] if updated else 'none', flush=True)
            else:
                assert 'no game' in office['subtitle'].lower()
                send('week')
                assert not any(p in names(send)[1] for p in expected)
                print('Week after bye: no repeated alert for still-injured starters', flush=True)
        else:
            target = find_row(roster, expected[0])
            moved = next(r for r in roster['rows'] if r['cells'][1] == 'RB2')
            send('raise', screen='Roster', key=moved['key'])
            assert names(send)[1] == expected
            assert find_row(send('view', screen='Roster'), expected[0])['cells'][1] == 'RB2'
            print('GM promoted', moved['cells'][0], 'ahead of the injured', expected[0], flush=True)
            for _ in range(10):
                send('week')
                state = read_career(save, include_history=False)
                player = next(p for p in state['clubs'][club]['players'] if str(p['id']) == target['key'])
                assert player['name'] not in names(send)[1]
                if player['weeksOut'] == 0:
                    print('Medically clear entering Week', state['week'], player['name'], flush=True)
                    break
            else:
                raise AssertionError('The saved seven-week injury was never cleared')
    with session(engine, out, original['id']) as send:
        assert not any(p in names(send)[1] for p in expected)


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf8')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('engine', type=Path)
    parser.add_argument('source', type=Path)
    parser.add_argument('out', type=Path)
    parser.add_argument('--calendar', action='store_true')
    parser.add_argument('--multiple', action='store_true')
    args = parser.parse_args()
    run(args.engine.resolve(), args.source.resolve(), args.out.resolve(), args.calendar, args.multiple)
