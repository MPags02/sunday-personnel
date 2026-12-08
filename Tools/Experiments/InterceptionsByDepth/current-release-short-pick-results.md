# Short interceptions on current main

The released visibility fix and current main each cover six regular-season calendars and 1,632 games.
The NFL reference covers the four complete seasons already checked into the audit.

| Air yards | First visibility release, INT / targets | Current main, INT / targets | NFL, INT / targets |
| --- | ---: | ---: | ---: |
| behind line | 180 / 15,772 (1.14%) | 167 / 15,834 (1.05%) | 92 / 12,125 (0.76%) |
| 0-9 | 690 / 63,953 (1.08%) | 728 / 65,441 (1.11%) | 489 / 34,097 (1.43%) |
| 10-19 | 344 / 10,582 (3.25%) | 365 / 10,819 (3.37%) | 520 / 14,231 (3.65%) |
| 20+ | 512 / 7,449 (6.87%) | 437 / 7,334 (5.96%) | 480 / 7,958 (6.03%) |

| Source | Targets below 10 | Named interceptions below 10 | Charted interceptions with return yards below 10 |
| --- | ---: | ---: | ---: |
| First visibility release | 81.56% | 50.41% | 51.87% |
| Current main | 81.74% | 52.74% | 53.97% |
| NFL | 67.57% | 36.75% | n/a |

First visibility release recorded 0 unseen uncharted short marker interceptions and 0 official interceptions without both a charted depth and a named target.

Current main recorded 0 unseen uncharted short marker interceptions and 0 official interceptions without both a charted depth and a named target.

| Counterfactual for short share of named picks | Share |
| --- | ---: |
| Current target mix and NFL risk | 55.83% |
| NFL target mix and current risk | 34.70% |

| Throw type below 10 air yards | First visibility release, INT / targets | Current main, INT / targets | Current share of short targets |
| --- | ---: | ---: | ---: |
| first read | 469 / 49,467 (0.95%) | 490 / 50,070 (0.98%) | 61.61% |
| outlet | 189 / 14,617 (1.29%) | 193 / 15,208 (1.27%) | 18.71% |
| screen | 157 / 11,924 (1.32%) | 166 / 12,121 (1.37%) | 14.91% |
| second read | 55 / 3,717 (1.48%) | 46 / 3,876 (1.19%) | 4.77% |

The two rate substitutions are descriptive comparisons. Read groups describe engine charting and can differ in coverage and field position.

Released visibility engine `468f0079eb76da5455591f86e7db8f973c69c525`. Current main `26b041c2f26ea7e7faf2d0eb7f3713ee159b0535`.
The released visibility counters came from artifact 16024504184 with SHA-256 `9a268f2e8f2f66e24f9c1451f91cf5cbff53ac6ae1f1c3a5ede8c67de758d9cc`.

## Consequence for the remaining issue

With current risk in each depth band, substituting the NFL target distribution gives a 34.70% short share of named interceptions against the 36.75% NFL reference. The current engine puts 81.74% of its named targets below ten air yards. The first read accounts for 61.61% of those short targets. The rollout should continue to measure target depth and interception rates separately when the route changes land. The earlier visibility fix still suppresses unseen, uncharted short marker picks in this sample.

The [corrected hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/48029693956/job/147351226956) reproduced the first calendar and reconciled the full sample against official quarterback attempts and interceptions. The pinned reducer reproduced this table from artifact 16154775002, 9,605 bytes, SHA-256 `b229a216ea0e80503018a7a238ed765ff272282a5ad626cd8fa6c6e4cf27c98f`.
