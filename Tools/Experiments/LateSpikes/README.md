# Late spikes in matched regular seasons

Eight complete opening calendars, 2,176 games per engine, on released `fb89b85b8f30fab00b47c0d07175c78bc2b88bc9` and the [wider-window review](https://github.com/MPags02/sunday-personnel/commit/7d4b5f851e7c4c6bad49499d4eb044a073f4fe51). Every arm kept the same rosters, fixtures and game seeds. Both repeated the first calendar exactly. The observer uses the gamebook's scoring accounting and records the next snap. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47483299544)

| Measure | Released | First review | Wider Q4 window | NFL reference in #407 |
| --- | ---: | ---: | ---: | ---: |
| First-half spikes per game | 0.253 | 0.129 | 0.129 | 0.11 |
| Fourth-quarter spikes per game | 0.014 | 0.063 | 0.103 | 0.14 |
| Seconds remaining on the median Q4 spike | 8 | 9 | 14 | 15 |
| Yards to goal on the median Q4 spike | 29 | 28 | 30 | 35 |

The wider window saved another snap after all 281 first-half spikes and all 225 fourth-quarter spikes. In the released engine, 29 first-half spikes ended without another snap. Fourth-quarter spikes were previously followed exclusively by kicks. In the wider review, 187 were followed by a scrimmage play or an accepted snap penalty, and 38 were followed by a kick attempt. All fourth-quarter spikes followed in-bounds snaps with the offense out of timeouts.

The new fourth-quarter rate remains below the issue's NFL reference. This sample still has no tied-game spikes. The closing-kick window allows them with no timeout left, and the current timeout choices seldom leave that situation. Compare after the independent #404 timeout release. [Issue and archived NFL rates](https://github.com/MPags02/sunday-personnel/issues/407)

[Wider-window counts and paired calendar intervals](wider-window-results.json) · [First-review counts](first-candidate-results.json)
