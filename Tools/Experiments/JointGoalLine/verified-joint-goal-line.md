# Combined fourth-and-goal and short-field rushing replay

The joint engine at `68a229ba` contains the queued fourth-and-goal comparison and both short-field rushing changes. In the [hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/48389528923), all 71 focused tests passed, including the original tackle and three-step pressure reference suites. The two existing observers recorded the same 4,352 regular-season games across four four-season careers. Both first-career ledgers repeated byte for byte. The tables use seasons two through four, totaling 3,264 matched games per arm.

All five artifact ZIPs and their enclosed file checksums matched. The fourth-down ledgers matched on career seed, season and fixture. In each of the joint arm's 16 seasons, the rushing and fourth-down ledgers agreed on game count and total points. The pinned rushing reducer reproduced the published, standalone and joint summaries byte for byte.

## Fourth-and-goal decisions in seasons two through four

| Situation | Published | #595 alone | Joint #595 and #594 | NFL 2022–24 |
| --- | ---: | ---: | ---: | ---: |
| Goal, 3–4 | 63 / 593 (10.62%) | 167 / 606 (27.56%) | 147 / 589 (24.96%) | 38 / 127 (29.92%) |
| Ordinary one-score goal, 3–4 | 21 / 323 (6.50%) | 90 / 356 (25.28%) | 64 / 321 (19.94%) | 18 / 76 (23.68%) |
| Goal, 5–9 | 65 / 736 (8.83%) | 96 / 739 (12.99%) | 108 / 731 (14.77%) | 26 / 224 (11.61%) |
| Ordinary one-score goal, 5–9 | 5 / 391 (1.28%) | 28 / 416 (6.73%) | 32 / 426 (7.51%) | 5 / 118 (4.24%) |

## Designed runs from the 5–9 in seasons two through four

| Measure | Published | #594 alone | Joint #595 and #594 | NFL 2022–24 |
| --- | ---: | ---: | ---: | ---: |
| Carries | 5,720 | 5,760 | 5,884 | 1,550 |
| Touchdown rate | 18.90% | 14.10% | 14.53% | 13.23% |
| No gain or a loss | 25.44% | 24.46% | 23.44% | 21.03% |
| Yards per carry | 2.644 | 2.584 | 2.654 | 2.612 |
| Gain of at least five yards | 27.94% | 26.39% | 27.38% | 24.71% |
| Touchdown among gains of at least five | 67.65% | 53.42% | 53.07% | 53.52% |
| Fumbles lost | 40 | 37 | 36 |  |

| Starting spot | Published TD | #594 alone TD | Joint TD |
| --- | ---: | ---: | ---: |
| 1 | 53.57% | 53.65% | 55.50% |
| 2–4 | 38.35% | 39.81% | 37.79% |
| 5–9 | 18.90% | 14.10% | 14.53% |
| 10–14 | 8.46% | 9.05% | 8.01% |
| 15–20 | 3.83% | 3.75% | 3.73% |

Points per club-game were 21.683 on published main, 21.927 with #595, 21.884 with #594, and 21.708 with both queued reviews.

## Release handoff

The 3–4 go-for-it rate remains 14.34 percentage points above published main, with an increase in each of the four careers. The joint 5–9 rate is 3.16 points above the NFL comparison. On designed runs from the 5–9, the joint result removes 4.37 points of the published touchdown rate and 2.00 points of the no-gain rate. Scoring across all games is within 0.03 points per club-game of published main. Later play counts can change after an earlier decision or result on the same schedule, so the ledgers retain both opportunity and event totals.

The current queue order applies the fourth-and-goal, escape pursuit and combined short-field reviews at rows 67, 68 and 71. The Mac release gate and verification on main remain required.

## Evidence

| Artifact | ID | ZIP SHA-256 |
| --- | ---: | --- |
| Published fourth-down ledger | 16309379120 | `ea1d5cf8cacd65f3d0d39508cab489c450607f12adc4b61ba897de417c431d46` |
| Published rushing ledger | 16310395790 | `4fec6f728adb64dcdfa664f8f920376e3ac4e3a4682be0fb27af30b028926baf` |
| #595 fourth-down ledger | 16311661574 | `11906ff41cf7cab5f38a3bb37fb48470624cf43376b6b3e209551f595f3cfae2` |
| #594 rushing ledger | 16325049692 | `ac36bee067ce0fbe1b7d5bb7a647a12222de17fa9043f535621b104dd82fb702` |
| Joint game and season ledgers | 16327684122 | `87f3c9adca6b7d78c1b3016dba58da7f7628cc4b8e4fcbe94a52c41bf6a84859` |

The [fourth-down study](https://github.com/MPags02/sunday-personnel/blob/64e23e73c6cef5d9a8b5d68eaa8f9e68493aac8d/Tools/Experiments/FourthDownDecisions/verified-settled-fourth-and-goal.md) gives the NFL sample and released comparison. The [short-field study](https://github.com/MPags02/sunday-personnel/blob/c4bf553258f295fa0dfe2b5a837784b08dca1c0d/Tools/Experiments/ShortFieldRuns/verified-combined-handoff-seasons.md) gives the underlying rushing sample.

To rebuild the tables, put the five extracted artifacts in folders named `base-fourth`, `base-rush`, `fourth-only`, `rush-only` and `joint` beside `reconcile.py`. Add `goal_line.py` and `compare.py` from the fourth-down study's revision and `reduce.py` from `d000ed2034646511f6642cd2f5f93b2752a3e7ab` under `Tools/Experiments/ShortFieldRuns`. Run `python3 -B reconcile.py`.
