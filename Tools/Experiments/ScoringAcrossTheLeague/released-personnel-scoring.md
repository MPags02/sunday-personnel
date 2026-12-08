# Scoring after the released personnel calls

Average scoring rose **0.281 points per club-game** in the matched cohort and **0.098** in the held-out cohort. The held-out interval spans zero. Across both cohorts, club seasons below 200 points rose from **164 to 182**, and seasons below 236 rose from **301 to 321**. The lowest opening-offense quartile accounted for 14 of the net 18 additional finishes below 200. Passing touchdowns rose in both cohorts. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47989486913)

The two public revisions use the same 48 starting calendars, with 13,056 regular-season fixtures per release. Each pair had the same schedule, human club, and opening offensive grades. The first calendar of each cohort repeated exactly on both releases. The observer matched the committed CPU trades to the saved journal and reconciled club points to fixture scores. The paired intervals resample entire league calendars 6,000 times. [Public engine comparison](https://github.com/MPags02/sunday-personnel/compare/d4230fb2155427db5c4adf8c0647b856b1ce387a...838e47a2286410b5e63a8bb54772e6a03ce23cd3)

## Regular-season scoring

| Cohort | Points per club-game | Paired change [95% interval] | Club seasons under 200 | Club seasons under 236 | Minimum |
| --- | ---: | ---: | ---: | ---: | ---: |
| Matched | 18.883 → 19.164 | +0.281 [+0.040, +0.508] | 85 → 93 | 166 → 163 | 61 → 98 |
| Held-out | 19.216 → 19.314 | +0.098 [-0.157, +0.378] | 79 → 89 | 135 → 158 | 59 → 57 |

The archived #123 NFL comparison averaged 21.77–23.01 points per club-game, with a lowest team total of 236. The released engine averaged 19.164 and 19.314 in the two cohorts. Cutoffs in the tables are strict. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)

## Teams by opening offensive strength

| Cohort | Opening offense quartile | Points per club-game | Club seasons under 200 | Club seasons under 236 |
| --- | ---: | ---: | ---: | ---: |
| Matched | 1 | 14.357 → 14.571 | 57 → 62 | 101 → 93 |
| Matched | 2 | 17.460 → 17.419 | 22 → 24 | 47 → 47 |
| Matched | 3 | 19.995 → 20.808 | 5 → 6 | 15 → 19 |
| Matched | 4 | 23.720 → 23.858 | 1 → 1 | 3 → 4 |
| Held-out | 1 | 14.483 → 14.240 | 55 → 64 | 87 → 96 |
| Held-out | 2 | 18.157 → 18.281 | 21 → 20 | 37 → 42 |
| Held-out | 3 | 20.475 → 20.490 | 2 → 5 | 8 → 16 |
| Held-out | 4 | 23.751 → 24.246 | 1 → 0 | 3 → 4 |

The same teams stay in their original groups. Quartile 1 has the lowest opening offensive grades. The added finishes below 200 are concentrated there. The increase in finishes below 236 is spread across the other three quartiles.

## Featured-game possessions and league production

| Cohort | Drives with a snap inside the 20 | Share of featured drives with a snap inside the 20 | Touchdowns per reached drive | Third downs converted |
| --- | ---: | ---: | ---: | ---: |
| Matched | 2214 → 2219 | 23.97% → 23.53% | 56.50% → 56.60% | 36.81% → 36.41% |
| Held-out | 2206 → 2273 | 23.99% → 24.45% | 56.53% → 57.41% | 37.62% → 37.43% |

| Cohort | Passing TD per club-game | Rushing TD per club-game | Made field goals per club-game | Punts per club-game | Week 1 points change [95% interval] |
| --- | ---: | ---: | ---: | ---: | ---: |
| Matched | 1.083 → 1.131 | 0.866 → 0.858 | 1.547 → 1.546 | 4.767 → 4.814 | +0.210 [-0.462, +0.883] |
| Held-out | 1.129 → 1.155 | 0.888 → 0.881 | 1.511 → 1.509 | 4.728 → 4.751 | +0.706 [-0.083, +1.527] |

The possession chart covers 17 featured regular-season games per calendar and both sides of each game. Week 1 is shown separately because the release changed play selection from the first simulated game. The comparison measures the shipped run/pass calls and second-back usage together.

The [machine-readable results](released-personnel-scoring.json) reproduced the hosted report byte for byte from the four checksum-verified source artifacts. The report SHA-256 is `0f0bd98ece9386c7a6beb7fc121d926e786919aaef973d1abe8576776d148931`.
