# Pass-breakup credit across four career seasons

Published Settings `61fd5545` ran six careers through four complete regular seasons using the normal career simulation and a consistent GM policy. The observer reconciled credited players across snap evidence, film, gamebooks, official player lines and club splits. Age 1 provides a comparison under the same career simulation. Ages 2–4 include the resulting roster changes and are the settled sample.

| Career age | Seasons | Games | All credits/team-game | Defended plays/team-game | Credited incompletions | Breakups/team-game | Mean breakups/club-season |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Age 1 | 6 | 1,632 | 2.673 | 2.659 | 17.20% | 2.004 | 34.1 |
| Age 2 | 6 | 1,632 | 2.651 | 2.641 | 17.42% | 2.022 | 34.4 |
| Age 3 | 6 | 1,632 | 2.617 | 2.605 | 16.94% | 1.938 | 32.9 |
| Age 4 | 6 | 1,632 | 2.686 | 2.675 | 17.16% | 1.999 | 34.0 |
| Ages 2–4 | 18 | 4,896 | 2.651 | 2.640 | 17.17% | 1.986 | 33.8 |
| #378 NFL comparison | | | 4.1 | | 30% | | ~70 |

The gamebook awards two player credits when one defender tips a pass and another intercepts it. The Box Score counts that snap once.

| Career age | Club-season P10 | Median | P90 |
| --- | ---: | ---: | ---: |
| Age 1 | 23.1 | 34.0 | 45.9 |
| Ages 2–4 | 23.0 | 33.0 | 46.0 |

| Defender position | Age 1 breakups and share | Ages 2–4 breakups and share |
| --- | ---: | ---: |
| CB | 2,002 (30.6%) | 5,648 (29.0%) |
| DT | 1,121 (17.1%) | 3,346 (17.2%) |
| EDGE | 1,461 (22.3%) | 4,237 (21.8%) |
| LB | 538 (8.2%) | 1,678 (8.6%) |
| S | 1,418 (21.7%) | 4,540 (23.3%) |
| WR | 0 (0.0%) | 1 (0.0%) |

| Named-target depth | Age 1 credited incompletions | Ages 2–4 credited incompletions |
| --- | ---: | ---: |
| behind | 636 / 2,292 (27.7%) | 1,701 / 6,408 (26.5%) |
| short | 3,487 / 15,532 (22.5%) | 10,376 / 44,981 (23.1%) |
| intermediate | 1,812 / 10,452 (17.3%) | 5,423 / 31,567 (17.2%) |
| deep | 560 / 6,663 (8.4%) | 1,845 / 21,587 (8.5%) |

| Seed | Age 1 mean breakups/club-season | Ages 2–4 mean breakups/club-season |
| --- | ---: | ---: |
| 30601 | 32.8 | 33.5 |
| 30602 | 36.1 | 32.5 |
| 30603 | 34.7 | 36.6 |
| 30611 | 33.4 | 32.5 |
| 30612 | 34.6 | 33.0 |
| 30613 | 32.8 | 34.4 |

## What stayed low in settled careers

The regular-season club lines average 33.77 breakups across 576 club-seasons. The six career means
range from 32.5 to 36.6, and the club-season 90th percentile is 46. The opening year averages 34.1.
The shortfall persists after roster turnover. The settled gamebooks include 19,345 credited
incompletions, 105 separately credited tips on interceptions, and 6,510 interceptions.
Corners and safeties account for 52.4% of the 19,450 official breakups. About 8.5% of deep
named-target incompletions earn breakup credit, compared with 17.2% at intermediate depth.

[Hosted replay and official season reconciliation](https://github.com/MPags02/sunday-personnel/actions/runs/48394118482)
· [Prior opening-roster replay](https://github.com/MPags02/sunday-personnel/blob/9c0a705133715e6b3dfba0489fe805f2cdb5d365/Tools/Experiments/PassBreakupRelease/released-rush-results.md)
· [Issue #378 and the NFL comparison](https://github.com/MPags02/sunday-personnel/issues/378)

All seven ZIPs matched the GitHub artifact digests. The pinned reducer reproduced the hosted table
byte for byte. A second count using the per-club official lines matched the total and the mean.
The earlier missed-throw candidate remains held at its pressure reference. The current run measures
the published engine.

| Artifact | ID | ZIP SHA-256 |
| --- | ---: | --- |
| settled-breakups-30601 | 16329029876 | `00bf7647296201aa3d77a45595215cbc2234fe09c27c8bc093623cbc3c800c91` |
| settled-breakups-30602 | 16331135604 | `66462596ef8f57bb3c9b1907c944e8a4e098658c0d52c2a8095a72aa30082917` |
| settled-breakups-30603 | 16330258383 | `53c920017882fe33774a3567077dfe12251c36a40a0678253061e95e172ce3d2` |
| settled-breakups-30611 | 16330079050 | `22439526cbe966ee9d0d4b043a49ed927e68a5a3de8ad8a6e52c2eee28919cbe` |
| settled-breakups-30612 | 16329353989 | `1158e00b420e5c0f1e62579eb56d93e2489dbc681b7037218799d87f5df699c0` |
| settled-breakups-30613 | 16328594498 | `de308905b6b1a86912d87ccbc82adec4c8680324de49b14873b806c43f7b6773` |
| settled-pass-breakup-summary | 16330373387 | `0fb0ca81b3bb4ac3056b9770328bf2854fd85b74ef14ebea76ca8020f99f03dc` |
