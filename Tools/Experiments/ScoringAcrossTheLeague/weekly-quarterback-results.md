# Quarterback depth and the low-scoring tail (#123)

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47651914679) reproduced both scorelines in each of the 136 original fixture replays for Golden Gate, Eastgate, Cedar Falls and Cypress City. It then held the opponent and game seed together from one release and crossed the selected club's quarterback room with its remaining personnel and staff plan. Each row uses the same fixtures for all five arms. Four earlier-context fixtures and two later-context fixtures are excluded because a player ID would otherwise appear on both clubs in at least one arm. [Previous selected-club and opponent replay](https://github.com/MPags02/sunday-personnel/blob/9ae93b4db3455ecdd5121cf012add7d1ea01cba9/Tools/Experiments/ScoringAcrossTheLeague/weekly-selected-and-opponent-results.md)

| Engine | Opponent and draw | Fixtures | All later | Earlier QBs only | Earlier rest of club | All earlier | QB contribution (95% interval) | Rest-of-club contribution (95% interval) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Earlier | Earlier | 64 | 10.98 | 12.94 | 16.36 | 17.64 | +1.62 [+0.30, +2.90] | +5.04 [+2.77, +7.30] |
| Earlier | Later | 66 | 10.71 | 11.21 | 13.82 | 14.82 | +0.75 [−0.82, +2.34] | +3.36 [+1.28, +5.42] |
| Later | Earlier | 64 | 9.97 | 10.69 | 12.56 | 13.69 | +0.92 [−0.19, +2.06] | +2.80 [+1.03, +4.60] |
| Later | Later | 66 | 9.15 | 11.09 | 14.52 | 13.53 | +0.48 [−0.78, +1.76] | +3.90 [+1.80, +6.07] |

All figures are points per club per game. Contributions average each swap's marginal effect across the two swap orders, including their interaction. The paired intervals resample weeks within each of the four clubs 10,000 times. The four clubs were selected for their scoring declines, so these intervals describe the selected calendars.

The same-player availability arm found no eligible kickoff change. Every quarterback present on a later kickoff roster had zero remaining injury weeks. Earlier rooms still changed the audited passer dropback totals in 35 of 66 fixtures on the later engine and opponent draws. In Golden Gate's 16 shared later-context fixtures, its earlier quarterback room changed dropback totals in 10 games and scored 142 points, matching the all-later team. The earlier remaining roster and plan scored 229. This leaves room for injury or roster decisions to have changed who reached the kickoff roster. The next useful split for these four clubs is pass protection, the rest of the supporting cast and staff plan. The comparison supports a larger role for the remainder of the club across all four contexts. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
