# Wide receivers and the low-scoring tail (#123)

The [64-arm replay](https://github.com/MPags02/sunday-personnel/actions/runs/47659480596) split the earlier and later RB, WR and TE depth charts while keeping the earlier or later combinations of offensive line, defense and special teams, and staff plan. It used the same six excluded fixture contexts as the [grouped supporting-cast replay](https://github.com/MPags02/sunday-personnel/blob/17c63cffa9b0a9ffdc5bb78b2b3f82fcbf83ff54/Tools/Experiments/ScoringAcrossTheLeague/weekly-supporting-roster-results.md). All 16 original grouped arms match their corresponding expanded arm game by game, including their exclusions. All four selected clubs and both released engines use the same opponent and game draw for every swap within a context.

| Engine | Opponent and draw | Shared fixtures | RB | WR | TE |
| --- | --- | ---: | ---: | ---: | ---: |
| Earlier | Earlier | 64 | +0.80 [−0.05, +1.67] | +2.42 [+1.59, +3.28] | −0.23 [−0.71, +0.26] |
| Earlier | Later | 66 | +0.62 [−0.04, +1.28] | +1.87 [+1.32, +2.46] | −0.12 [−0.51, +0.27] |
| Later | Earlier | 64 | +0.81 [−0.13, +1.75] | +2.18 [+1.29, +3.04] | −0.26 [−0.82, +0.26] |
| Later | Later | 66 | +0.70 [−0.11, +1.48] | +2.25 [+1.27, +3.23] | −0.15 [−0.56, +0.24] |

Effects are points per club per game. The eight non-skill backgrounds keep the weights from the grouped study. Within each background the three position effects average over all six swap orders, so they add to the earlier reported combined skill effect before rounding. Brackets show paired 95% intervals from 6,000 resamples of weeks within each club. The selected clubs had unusually low later scoring. The result describes their calendars.

| Engine | Opponent and draw | Under 12 points | Pressured dropbacks | Sacks per dropback | Offensive touchdowns per game |
| --- | --- | ---: | ---: | ---: | ---: |
| Earlier | Earlier | −13.04 pp | −2.52 pp | −0.98 pp | +0.26 |
| Earlier | Later | −7.30 pp | −2.77 pp | −1.12 pp | +0.21 |
| Later | Earlier | −10.50 pp | −2.42 pp | −0.96 pp | +0.22 |
| Later | Later | −11.01 pp | −2.61 pp | −1.05 pp | +0.21 |

All changes in the second table are attributable to the WR swap under the same weighting. Their respective paired intervals exclude zero in all contexts. The earlier receiver groups also added 0.25–0.29 red-zone trips per game and 0.19–0.31 yards per early-down snap. The aggregate pressure and sack shares include any change in play selection and time in the pocket. The receiver depth swaps can change who starts, player ability and temporary availability. Separate those inputs on the matched clubs before changing the catch or pressure mechanics. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
