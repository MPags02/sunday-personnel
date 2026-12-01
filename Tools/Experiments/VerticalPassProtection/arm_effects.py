"""Compare paired games with a starter given two arm-strength grades drawn from his league."""
from argparse import ArgumentParser
from collections import defaultdict
import json
from pathlib import Path
from random import Random
from statistics import mean

from summarize import rate


def observe(files):
    rows = [r for f in files for r in json.loads(f.read_bytes())]
    by_club = defaultdict(lambda: defaultdict(list))
    grades = {}
    games = 0
    for row in rows:
        key = (row['seed'], row['club'])
        grades[row['seed']] = row['armPower']
        assert row['armPower']['higher'] > row['armPower']['lower']
        assert len(row['alternatives']) == 8 and len(row['replacements']) == 2
        rates = {}
        for name, line in row['alternatives'].items():
            rates[name] = rate(line)
            rates[name]['twentyAirYardCompletionsPer100Dropbacks'] = 100 * line['twentyYardCatches'] / line['dropbacks']
            games += line['games']
        for front in ('starters', 'reserves'):
            for metric in next(iter(rates.values())):
                def v(style, power):
                    return rates[f'{front}_{style}_{power}Power'][metric]
                short = v('short', 'higher') - v('short', 'lower')
                vertical = v('vertical', 'higher') - v('vertical', 'lower')
                for effect, value in [('higherArmWithShort', short), ('higherArmWithVertical', vertical),
                                      ('additionalArmEffectWithVertical', vertical-short)]:
                    by_club[key][front, metric, effect].append(value)
    keys = list(by_club)
    random = Random(165479)
    resamples = [random.choices(keys, k=len(keys)) for _ in range(2500)]
    effects = {}
    for comparison in by_club[keys[0]]:
        front, metric, effect = comparison
        clubs = {k: mean(by_club[k][comparison]) for k in keys}
        draws = sorted(sum(clubs[k] for k in sample)/len(keys) for sample in resamples)
        effects.setdefault(front, {}).setdefault(metric, {})[effect] = {
            'difference': round(mean(clubs.values()), 4),
            'clubSeasonBootstrap95': [round(draws[int(p*len(draws))], 4) for p in (.025, .975)]}
    return dict(totalFullGameReplays=games, weeklyPairings=len(rows), clubSeasons=len(keys),
                startingQuarterbackArmPowerPercentiles=grades, pairedEffects=effects)


if __name__ == '__main__':
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('weekly', type=Path, nargs='+')
    args = parser.parse_args()
    args.output.write_text(json.dumps(observe(args.weekly), indent=2) + '\n', encoding='utf8')
