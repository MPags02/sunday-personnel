# Released pass-breakup credits after #572

The published engines at `7b2b0ee4` and `88a531fe` replayed the same six 272-game opening-roster calendars. Each of the 1,632 fixtures and each opening roster matched. The observer reconciled the credited defender on every breakup and interception to the player lines, verified breakup film identity, and reconciled official incompletions.

| Measure | Before #572 | After #572 | #378 NFL benchmark |
| --- | ---: | ---: | ---: |
| Official breakup and interception credits per team-game | 2.291 | 2.702 | 4.1 |
| Distinct defended plays per team-game | 2.285 | 2.695 |  |
| Incompletions with a credited breakup | 17.39% | 17.41% | 30% |
| Official breakups per team-game | 1.806 | 2.021 |  |
| Official breakups per 17 team-games | 30.7 | 34.4 | ~70 per team-season |

The player-credit count can include two defenders when a rusher tips a pass to a teammate for an interception. The Box Score counts that snap once. The 17-game rate is an opening-roster projection. The original season-line benchmark used settled careers.

| Event total | Before #572 | After #572 |
| --- | ---: | ---: |
| Official incompletions | 33,785 | 37,756 |
| Clock spikes | 238 | 232 |
| Throwaways | 2,964 | 2,416 |
| Receiver drops | 2,306 | 2,125 |
| Credited incompletions | 5,876 | 6,575 |
| Interceptions | 1,581 | 2,221 |
| Tips with a separate breakup credit | 20 | 23 |

| Defender position | Before breakups | After breakups | After share |
| --- | ---: | ---: | ---: |
| CB | 1,834 | 2,031 | 30.8% |
| DT | 1,021 | 1,137 | 17.2% |
| EDGE | 1,370 | 1,410 | 21.4% |
| LB | 529 | 567 | 8.6% |
| S | 1,142 | 1,453 | 22.0% |

| Named-target depth | Before credited incompletions | After credited incompletions |
| --- | ---: | ---: |
| behind | 689 / 2,812 (24.5%) | 642 / 2,337 (27.5%) |
| short | 4,098 / 18,741 (21.9%) | 3,601 / 15,785 (22.8%) |
| intermediate | 745 / 4,662 (16.0%) | 1,719 / 9,786 (17.6%) |
| deep | 344 / 4,368 (7.9%) | 613 / 7,200 (8.5%) |

| Seed | Before breakups per team-game | After breakups per team-game |
| --- | ---: | ---: |
| 30601 | 1.726 | 2.035 |
| 30602 | 1.781 | 2.033 |
| 30603 | 1.860 | 2.099 |
| 30611 | 1.923 | 1.969 |
| 30612 | 1.792 | 2.039 |
| 30613 | 1.756 | 1.954 |

## Remaining gap

Breakups per team-game rose in all six calendars. The pool of incompletions grew by 3,971.
Holding the pre-release breakup rate fixed would account for about 691 of the 699 additional
credited incompletions. The rate across all incompletions remained near 17.4%, roughly
12.6 percentage points below the issue's NFL benchmark. The total of breakup and interception
credits reached 2.70 per team-game against 4.1. The additional interceptions accounted for
640 of the 1,342 additional defender credits.

Corners and safeties received 3,484 of the 6,598 official breakups after the update (52.8%).
On named targets, credit remained least frequent on deep incompletions. About half of the
opening-roster gap to the NFL team-season benchmark remained even after the volume increase.

| Breakup contact on a credited incompletion | Before #572 | After #572 |
| --- | ---: | ---: |
| At the ball | 2,575 | 3,094 |
| At the line | 2,371 | 2,524 |
| At the catch point | 930 | 957 |

The earlier [interception-depth replay](https://github.com/MPags02/sunday-personnel/actions/runs/48239898700)
independently counted the same 5,876 and 6,575 named-target breakups on these published engines.
Rerunning the report reducer reproduced the [hosted pass-breakup summary](https://github.com/MPags02/sunday-personnel/actions/runs/48242894459)
byte for byte after verifying all three archive checksums. The comparison covers 17-game
opening-roster calendars. The issue's settled-career production target remains open.
