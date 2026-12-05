# Kickoff coverage personnel

The [2025 play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp), [participation](https://github.com/nflverse/nflverse-data/releases/tag/pbp_participation) and [weekly rosters](https://github.com/nflverse/nflverse-data/releases/tag/weekly_rosters) are distributed by nflverse. FTN Data supplies 2025 participation, available via nflverse under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Run `python3 nfl.py` to regenerate the published counts. The asset hashes below identify the inputs for the snapshot.

| Asset | SHA-256 |
| --- | --- |
| play_by_play_2025.csv.gz | `c5d8ea60b5b9163a6db133a0a7a868fb4a325cda03a22e9e1cf620a6868ac280` |
| pbp_participation_2025.csv | `59069adfee7b0f464befba8a5e8be331e523633cc6a7ab403d37bcbcdfbe66ac` |
| roster_weekly_2025.csv.gz | `f3fbe6bb1b56a0f51c4b6d5793f8bc3b46da2d54c070572144b8771912eeaaec` |

The 2025 sample selects regular-season plays with a listed returner and return yards, and excludes descriptions identifying an onside kick or a safety restart. It identifies the coverage side by the listed kicker among eleven distinct participants, then maps the players' positions using the weekly roster for that club. Fullbacks and running backs share a group. The first credited tackler from the kicking club comes from the solo, primary-with-assist, or assist fields, in that order. Lineups and tackles describe different samples. Two of 2,076 ordinary returns lack a complete kicking lineup, and 16 have no credited tackle from the kicking club.

From the 2,074 complete coverage lineups, 1,334 had a running back or fullback and 446 had at least two. The usual game lineup reserves its last three slots for one receiver, one tight end and one edge defender. The game candidate allows healthy reserves from either side of the ball to compete for those three assignments, drawing from the club's depth chart and current workload.

## Paired game results

[Replay 47489005855](https://github.com/MPags02/sunday-personnel/actions/runs/47489005855) used the first 160 regular-season fixtures from each of six generated leagues. Both engines use the same seeds and fixtures. The control recorded 6,729 ordinary returns. The candidate recorded 6,662. The position values below are the average number of players on the kicking unit per return.

| Coverage personnel | Public main | Reserve competition | NFL 2025 |
| --- | ---: | ---: | ---: |
| Running backs or fullbacks | 0.00 | 1.05 | 0.87 |
| Wide receivers | 1.00 | 0.53 | 0.64 |
| Tight ends | 1.00 | 0.66 | 0.52 |
| Edge defenders | 1.00 | 0.70 | 0.51 |
| Linebackers | 3.00 | 3.06 | 3.53 |
| Safeties | 2.00 | 2.00 | 2.23 |
| Cornerbacks | 2.00 | 2.00 | 1.63 |
| Returns with at least one running back or fullback | 0.0% | 60.8% | 64.3% |
| Returns with at least two running backs or fullbacks | 0.0% | 33.4% | 21.5% |

The candidate reduced the difference across the three positions reported in #413. Its two sets of three leagues put a running back on 63.6% and 58.0% of returns. The share of units that carried multiple backs was higher than the NFL sample.

Under the current return model, average gain went from 25.88 to 25.00 yards and the 40-yard return rate from 4.2% to 3.1%. The direction held in both sets of three leagues. Claude's #403 changes the return model and adds individual tackle credit. The kickoff lineup must be rechecked on that engine for primary tackles by position, average gain, long returns and the release benchmarks before the patch enters the queue.

All 26 focused tests passed, including the new two-reserve-back and fatigue case, the onside and safety restart checks, and both released pressure-reference suites. [Test log](https://github.com/MPags02/sunday-personnel/actions/runs/47489005855/job/145577202867).
