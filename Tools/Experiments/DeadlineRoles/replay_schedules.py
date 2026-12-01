"""Play two complete seasons and a Week 9 trade; preserve published dates on old saves."""
import argparse
import collections
from pathlib import Path
import shutil
import sys
import tempfile

from replay import buy_receiver, call, fork, read_career, session
from replay_tight_end_careers import advance_market, pickable


def dates(state):
    return sorted((g['id'],g['week'],g['home'],g['away']) for g in state['schedule'] if g['week'] <= 18)


def review(state, club):
    regular = [g for g in state['schedule'] if g['week'] <= 18]
    final = [g for g in regular if 'homeScore' in g and 'awayScore' in g]
    assert len(regular) == len(final) == 272
    rests = {}
    for team in range(32):
        weeks = [g['week'] for g in regular if team in (g['home'],g['away'])]
        assert len(weeks) == len(set(weeks)) == 17
        rests[team], = set(range(1,19)) - set(weeks)
    print(state['year'],state['clubs'][club]['name'],'bye',rests[club], 'all team byes',sorted(collections.Counter(rests.values()).items()),
          '272 final games',flush=True)
    return rests


def next_season(send):
    advance_market(send)
    board = send('draft')
    while board.get('phase') == 'Draft':
        pick = pickable(board)[0]
        board = send('pick',key=pick['key'],screen='Scouting')
    send('finishPreseason')
    send('camp')
    send('next')


def club_lines(state, club):
    lines = state['teamStatistics'].get(str(club), {})
    for line in lines.values():
        for group, key in ((line.get('film', {}).get('receivingAlignment', {}), 'locations'),
                           (line.get('rushUsage', {}), 'runs')):
            entries = group.get(key)
            if isinstance(entries, list):
                # The serializer can emit an enum-keyed map in any order on reload.
                group[key] = dict(zip(entries[::2], entries[1::2], strict=True))
                assert len(group[key]) * 2 == len(entries)
    return lines


def verify_rest(before, after):
    week = before['week']
    playing = {g[side] for g in before['schedule'] if g['week'] == week for side in ('home','away')}
    recoveries = []
    for club in before['clubs']:
        team = club['id']
        if team in playing:
            continue
        assert club_lines(before, team) == club_lines(after, team), (before['year'], week, team)
        updated = {p['id']:p for p in after['clubs'][team]['players']}
        for p in club['players']:
            remaining = p.get('weeksOut',0)
            if remaining > 2 and p['id'] in updated:
                assert updated[p['id']]['weeksOut'] == remaining - 1
                recoveries.append((club['name'],p['name'],remaining,remaining-1))
    print('Week',week,'idle clubs with unchanged club game statistics',32-len(playing),
          'active-roster recoveries with at least three weeks remaining',len(recoveries),recoveries[:3],flush=True)


def run(engine, original, output, seed, reference):
    if original:
        before, save = fork(original, output)
        club = before['userClub']
        assert before['week'] == 8
    else:
        output.mkdir(parents=True,exist_ok=False)
        with session(engine,output) as send:
            jobs = send('new',seed=seed)
            opened = jobs['rows'][0]
            save = output / (jobs['careerID'] + '.career')
            send('job',key=opened['key'])
            before = read_career(save,include_history=False)
            club = before['userClub']
            print('accepted job',opened['cells'][:2],flush=True)
    baseline = dates(before)
    if reference and not original:
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            with session(reference,folder) as send:
                control = send('new',seed=seed)
                send('job',key=control['rows'][0]['key'])
                old = read_career(folder / (control['careerID'] + '.career'),include_history=False)
            assert old['offices'] == before['offices'] and old['openings'] == before['openings']
            assert old['random'] == before['random'] and old['clubs'] == before['clubs']
            assert [(i,h,a) for i,_,h,a in dates(old)] == [(i,h,a) for i,_,h,a in baseline]
            assert dates(old) != baseline
            print('Original game and new calendar agree on the 32 job records, opening offers, roster, game random state and all home fields/opponents',flush=True)
    with session(engine,output,before['id']) as send:
        for _ in range(before['week'],9):
            send('week')
    with session(engine,output,before['id']) as send:
        state = read_career(save,include_history=False)
        assert state['week'] == 9 and dates(state) == baseline
        office = send('view',screen='Office')
        last = next(r for r in office['rows'] if r['key'] == 'last-game')
        archive = next(a['option'] for a in last['actions'] if a['title'] == 'Open game')
        first_open = send('view',screen=archive)
        original_game = (first_open['title'],first_open['subtitle'])
        assert any(a['title'] == 'Box score' for a in first_open['actions'])
        if original:
            desk = send('view',screen='Trade calls')
            offer = next(r for r in desk['rows'] if r['cells'][0] == 'Incoming call' and 'Lorenzo Ibrahim' in r['detail'])
            print('Week 9',office['subtitle'],offer['detail'].splitlines()[:5],flush=True)
            desk = send('acceptTrade',key=offer['key'],screen='Trade calls')
            assert any('Hunter Smith' in str(r['cells']) for r in desk['rows'])
        else:
            player, _, room, proposal = buy_receiver(send,club)
            assert call(proposal,'completeProposal')
            desk = send('completeProposal',screen=room)
            arrival = next(r for r in desk['rows'] if r['key'] == player)
            print('Week 9',office['subtitle'],'trade arrival',arrival['cells'],flush=True)
        prior_to_games = read_career(save,include_history=False)
        send('week')
        verify_rest(prior_to_games,read_career(save,include_history=False))
        assert 'closed' in send('view',screen='Trade calls')['subtitle'].lower()
        send('seasonEnd')
    with session(engine,output,before['id']) as send:
        first = read_career(save,include_history=False)
        assert dates(first) == baseline
        old_byes = review(first,club)
        if original:
            assert set(old_byes.values()) == {8,9}
        else:
            assert 8 <= len(set(old_byes.values())) <= 9
        shutil.copyfile(save,output/'first-review.career')
        next_season(send)
        opening = read_career(save,include_history=False)
        second_schedule = dates(opening)
        assert opening['year'] == first['year'] + 1
        send('seasonEnd')
    with session(engine,output,before['id']) as send:
        second = read_career(save,include_history=False)
        assert dates(second) == second_schedule
        new_byes = review(second,second['userClub'])
        assert 8 <= len(set(new_byes.values())) <= 9 and new_byes != old_byes
        reopened = send('view',screen=archive)
        assert (reopened['title'],reopened['subtitle']) == original_game
        assert any(a['title'] == 'Box score' for a in reopened['actions'])
        print('Reopened dated game',archive,*original_game,flush=True)
        print('Moved bye for',sum(new_byes[t] != old_byes[t] for t in new_byes),'of 32 clubs on year transition',flush=True)


if __name__ == '__main__':
    if hasattr(sys.stdout,'reconfigure'):
        sys.stdout.reconfigure(encoding='utf8')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('engine',type=Path)
    parser.add_argument('output',type=Path)
    parser.add_argument('--seed',type=int,default=26901)
    parser.add_argument('--old-week-eight',type=Path)
    parser.add_argument('--reference-engine',type=Path)
    args = parser.parse_args()
    run(args.engine.resolve(),args.old_week_eight,args.output.resolve(),args.seed,
        args.reference_engine.resolve() if args.reference_engine else None)
