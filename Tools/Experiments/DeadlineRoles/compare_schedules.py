"""Compare two complete calendar exports from ObserveByes.swift, year by year."""
import argparse
import collections
import itertools
import json
from pathlib import Path


def main(before, after):
    assert before.keys() == after.keys()
    summary = {}
    for source, calendars in [('original', before), ('candidate', after)]:
        idle = collections.Counter()
        stretches = collections.Counter()
        unavailable = collections.Counter()
        after_bye = collections.Counter()
        unequal_rest = collections.Counter()
        club_weeks = collections.defaultdict(set)
        profiles = set()
        for year, games in sorted(calendars.items()):
            by_week = collections.defaultdict(dict)
            for g in games:
                h, a, w = g['home'], g['away'], g['week']
                assert h not in by_week[w] and a not in by_week[w]
                by_week[w].update({h:a, a:h})
                if w >= 16:
                    assert h // 4 == a // 4
            profile = tuple(32 - len(by_week[w]) for w in range(1, 19))
            profiles.add(profile)
            if source == 'candidate':
                assert all(profile[w - 1] == 0 for w in (1,2,3,4,15,16,17,18))
                assert 8 <= sum(n > 0 for n in profile) <= 9
                assert all(n in (0,2,4,6) for n in profile)
            for t in range(32):
                rests = [w for w in range(1,19) if t not in by_week[w]]
                assert len(rests) == 1
                bye = rests[0]
                idle[bye] += 1
                club_weeks[t].add(bye)
                upcoming = [by_week[w][t] for w in range(1,19) if w != bye]
                assert len(upcoming) == 17 and len(set(upcoming)) == 14
                # Opponents met twice are exactly the three division opponents.
                assert {x for x,n in collections.Counter(upcoming).items() if n == 2} == {x for x in range(t//4*4, t//4*4+4) if x != t}
                for w in range(1,19):
                    if t in by_week[w] and w > 1 and by_week[w][t] not in by_week[w-1]:
                        after_bye[(year,t)] += 1
                        if t in by_week[w-1]:
                            unequal_rest[(year,t)] += 1
                group = sorted((g for g in games if t in (g['home'],g['away'])), key=lambda g:g['week'])
                run = max(len(list(seq)) for _,seq in itertools.groupby(g['away'] == t for g in group))
                stretches[run] += 1
                # Calendar is resolved by week. No dates/kickoff slots imply no hour-level rest measure.
                unavailable[sum(1 for a,b in zip(group, group[1:]) if b['week'] - a['week'] < 1)] += 1
        print(source,'idle teams per week',sorted(idle.items()),'annual shapes',len(profiles),
              'different byes per club',min(map(len,club_weeks.values())),max(map(len,club_weeks.values())),
              'longest home or road stand by team-season',sorted(stretches.items()),
              'club-seasons with zero overlapping fixtures',unavailable[0],
              'times facing a team off its bye', max(after_bye.values(),default=0),
              'max per team-season; asymmetric rest disadvantages',max(unequal_rest.values(),default=0))
        summary[source] = (len(calendars),sum(map(len,calendars.values())))
    for year in before:
        freeze = lambda g: (g['id'],g['home'],g['away'])
        assert sorted(map(freeze,before[year])) == sorted(map(freeze,after[year]))
        final = lambda games: sorted((g['week'],*freeze(g)) for g in games if g['week'] >= 15)
        assert final(before[year]) == final(after[year])
    print('Identical game IDs, home fields, opponents and final four rounds:', summary['candidate'])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('original',type=Path)
    parser.add_argument('candidate',type=Path)
    args = parser.parse_args()
    main(*(json.loads(p.read_text(encoding='utf8')) for p in (args.original,args.candidate)))
