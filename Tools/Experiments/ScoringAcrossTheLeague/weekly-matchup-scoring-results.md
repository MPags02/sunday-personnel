# Four low-scoring teams with their actual weekly matchups (#123)

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47648951409) recovered each selected team's weekly kickoff rosters and coaching plans, and the exact game seeds, from both released engines. It verified all eight calendar totals during capture and reproduced the 136 original fixture scorelines. Eight combinations cross the two engines, two sets of weekly matchups and two sets of game seeds, for 544 replayed games across 68 matched fixtures. [The preceding frozen opening-roster result](https://github.com/MPags02/sunday-personnel/blob/e25ff7f73e69cd0bf464363e2ae90f9fb44ec9e9/Tools/Experiments/ScoringAcrossTheLeague/frozen-offense-results.md) measured a different comparison with fresh draws.

| Selected club | Original calendar points, earlier → latest | Engine contribution | Weekly matchup contribution | Game seed contribution |
| --- | ---: | ---: | ---: | ---: |
| Golden Gate | 288 → 145 | −7.5 | −124.5 | −11.0 |
| Eastgate | 335 → 199 | −76.2 | −81.7 | +21.8 |
| Cedar Falls | 272 → 110 | −40.3 | −105.3 | −16.3 |
| Cypress City | 293 → 173 | −16.5 | −82.5 | −21.0 |
| All four, points per game | 17.47 → 9.22 | −2.07 | −5.79 | −0.39 |
| 95% paired interval, points per game | | −3.58 to −0.54 | −7.19 to −4.46 | −1.48 to +0.64 |

Each contribution averages the marginal change across all six orders in which the three factors can be swapped. The changes sum to the full 8.25-point decline per game. The intervals resample the 17 matched fixtures within each fixed team 10,000 times. Weekly matchups account for about 70% of the decline in these four selected teams. That factor includes personnel, availability and weekly plans on both sides of each fixture, as they evolved in their original careers.

| Offensive measure | Earlier calendar → latest | Engine contribution | Weekly matchup contribution | Game seed contribution |
| --- | ---: | ---: | ---: | ---: |
| First- and second-down yards per snap | 4.35 → 3.58 | −0.17 | −0.64 | +0.04 |
| Red-zone drives per game | 2.53 → 1.59 | −0.21 | −0.58 | −0.15 |
| Red-zone touchdown conversion | 55.81% → 47.22% | −1.63 pp | −9.51 pp | +2.54 pp |

These four teams were selected for their unusually large declines. The next comparison should swap the selected team's weekly inputs and the opponent's inputs separately, then test any proposed change on the full earlier and independent seed cohorts. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
