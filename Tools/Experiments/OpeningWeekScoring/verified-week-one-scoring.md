# Week 1 scoring across the published release steps

Each revision has 48 identical calendar and GM selections, with 768 Week 1 fixtures and matching opening offensive grade totals. The endpoints are the verified regular-season replays. Intermediates advance the same careers by one week. Intervals resample calendar pairs. Differences include how each revision prepares its own games.

## Matched

| Stage | Points per club-game | Change from previous stage [95% interval] |
| --- | ---: | ---: |
| Published pre-redesign (26b041c2) | 19.328 | — |
| Redesign before coaching (b80c60f7) | 19.328 | +0.000 [+0.000, +0.000] |
| Adaptability (67fb03e4) | 18.730 | -0.598 [-1.286, +0.065] |
| Fourth-down and try Evaluation (100bffe2) | 18.473 | -0.258 [-0.617, +0.091] |
| Pre-snap discipline (7081521a) | 18.374 | -0.099 [-0.501, +0.289] |
| Ball security (8803edb3) | 18.520 | +0.146 [-0.172, +0.483] |
| Defender credit and published close (cc15086c) | 18.520 | +0.000 [+0.000, +0.000] |

Published Week 1 change was -0.809 [-1.530, -0.081] points per club-game.

## Held-out

| Stage | Points per club-game | Change from previous stage [95% interval] |
| --- | ---: | ---: |
| Published pre-redesign (26b041c2) | 19.392 | — |
| Redesign before coaching (b80c60f7) | 19.392 | +0.000 [+0.000, +0.000] |
| Adaptability (67fb03e4) | 18.022 | -1.370 [-2.107, -0.661] |
| Fourth-down and try Evaluation (100bffe2) | 17.980 | -0.042 [-0.522, +0.405] |
| Pre-snap discipline (7081521a) | 17.740 | -0.241 [-0.611, +0.092] |
| Ball security (8803edb3) | 18.083 | +0.344 [+0.074, +0.671] |
| Defender credit and published close (cc15086c) | 18.083 | +0.000 [+0.000, +0.000] |

Published Week 1 change was -1.309 [-2.007, -0.638] points per club-game.

## Findings and verification

The redesign predecessor matches both recorded scores in all 768 pre-release Week 1 fixtures. Adaptability produced the largest drop in both cohorts, at 0.598 points per club-game in the matched sample and 1.370 in the held-out sample. The matched interval spans zero. Later ball-security changes recovered 0.344 in the held-out cohort. The ball-security revision and the final release match both scores again in all 768 fixtures.

The Adaptability revision changed coaching and game-management behavior together. This comparison identifies the revision in which the drop appeared. A fixed-game replay would be needed to attribute the change to an individual rule within that revision.

Recovered the hosted report byte for byte from 13 checksum-verified inputs. The hosted report ZIP was also checksum-verified. [Hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/48149837701) [Observer and endpoint pins](https://github.com/MPags02/sunday-personnel/tree/8979be7568b22a6e26f4c82d5621ffab7b16476d/Tools/Experiments/OpeningWeekScoring)

| Stage | Artifact ID | ZIP SHA-256 |
| --- | ---: | --- |
| redesign | 16210926693 | `2faa2c4d209d5b3a97868331884e2b1c354178ea6cc60330f344c883bdc64b02` |
| adaptability | 16209113181 | `723cfb3224b82bcb5da91c2ff301bcfe2f99d1f7cf8a12170102876b5c8c0240` |
| evaluation | 16209228097 | `6cd6441b22b805775a2f63124ae7e0300145149ff4653b5cf4073fcad15b6b14` |
| discipline | 16210702901 | `cd801d3af2e7befe53bc74e7d1a837ff8d98c8d85a3792b8c8f4d758f29e42c6` |
| ball-security | 16210029449 | `cf1cb76e3da7f5b2c3e34de5232360ed59db89480c703ffa2111b2f08bb10115` |
| Hosted report | 16209678189 | `a23d57f70c0e02b45d020e3720871e975003905f3447dfef24c854bbd9b79679` |
