# Scoring after one acquired receiver joins the kickoff roster (#123)

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47670874229/job/146149429280) swaps each of the three acquired receivers from the [roster trace](receiver-roster-movement-results.md) into his recorded healthy depth slot on the later club. It keeps the later club's other players and staff plan, the opponent, and the game draw fixed within each fixture. The comparison uses the healthy kickoffs where the original later roster, single acquisition, and full earlier receiver room could all play.

The two released engines reproduced their original scores for 136 fixtures. Each baseline and full receiver-room result, including identity conflicts, matched the [earlier receiver-input replay](https://github.com/MPags02/sunday-personnel/actions/runs/47666474827) across 544 fixture and arm combinations. The independent roster trace also matched the swap's player IDs, grades, healthy ranks, and eligibility in every fixture.

| Engine | Opponent and draw | Club-games | Single acquisition, points/game | Full earlier receiver room, points/game |
| --- | --- | ---: | ---: | ---: |
| Earlier | Earlier | 36 | +3.92 [+0.94, +7.19] | +5.58 [+2.58, +8.56] |
| Earlier | Latest | 37 | +1.27 [-1.81, +4.14] | +2.22 [-1.19, +5.43] |
| Latest | Earlier | 36 | +4.75 [+1.83, +7.67] | +4.36 [+2.03, +6.67] |
| Latest | Latest | 37 | +4.35 [+1.70, +7.05] | +5.46 [+2.76, +8.14] |

The figures are paired changes from the intact later roster. Brackets show 95% intervals from resampling the eligible fixture pairs within each club. The same selected clubs recur in each row, so these intervals describe variation among their sampled games.

The later engine with the later opponents and draws gives the directly comparable modern calendar. Restoring one receiver raised scoring by 4.35 points per game across its 37 common club-games. Games below 12 points fell from 24 to 18, offensive touchdowns rose from 0.76 to 1.08 per game, and red-zone trips rose from 1.62 to 2.14. Receiver yards rose from 82.8 to 125.8 per game. The full earlier receiver rooms cut the count below 12 points to 13.

| Receiver inserted | Common club-games | Intact later points/game | Single acquisition points/game | Full earlier room points/game |
| --- | ---: | ---: | ---: | ---: |
| Kwame Nelson, Golden Gate | 11 | 8.64 | 12.91 | 11.36 |
| Edgar Morales, Eastgate | 12 | 11.83 | 14.33 | 14.75 |
| Charles Foster, Cedar Falls | 14 | 5.14 | 11.14 | 14.93 |

Roster identity conflicts exclude Golden Gate week 16 from both opponent contexts and Eastgate week 7 from the earlier context. Cypress City had no acquisition to insert. Its single-acquisition control exactly matches its intact later roster on every playable fixture. Cypress City's original 120-point scoring drop remains outside this trade explanation.

The three trades help explain part of the scoring decline in these selected careers. Effects differ with the engine and opponent context, and the replay holds later roster decisions and game draws fixed. It gives the [rival trade work](https://github.com/MPags02/sunday-personnel/issues/387) a measurement of kickoff value in these games. League scoring and trade frequency still require the broader calendars from [#123](https://github.com/MPags02/sunday-personnel/issues/123).

Run [the analysis](receiver-acquisition-results.py) with the new acquisition artifact directory, the earlier receiver-input artifact directory, the earlier and later roster trace JSON files, and [the original score controls](receiver-roster-controls.json).
