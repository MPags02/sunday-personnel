# Red-zone drive replay after the pressure refit

Six matched careers ran for four regular seasons, with 6,528 games per arm. The [public job](https://github.com/MPags02/sunday-personnel/actions/runs/47605204937/job/145942134112) measures `229363b4`. The [projected pair](https://github.com/MPags02/sunday-personnel/actions/runs/47605565608) uses `842946f5` before and `4bd07826` after the queued goal-line breakup. That projection holds the previous #421 and #441 entries. The #421 retry now has a new slot, so use this study for the paired effect and verify the current release order separately. The [NFL reference](README.md) covers the 2021–24 regular seasons.

| Measure | Public | Projected control | With goal-line breakup | NFL |
| --- | ---: | ---: | ---: | ---: |
| Touchdowns per trip | 24,577 / 41,245 (59.59%) | 22,870 / 39,030 (58.60%) | 22,694 / 39,294 (57.75%) | 55.78% |
| Touchdowns per drive with a red-zone scrimmage snap | 24,528 / 40,245 (60.95%) | 22,820 / 37,929 (60.16%) | 22,633 / 38,138 (59.34%) | 57.11% |
| Passing touchdowns per trip | 13,554 / 41,245 (32.86%) | 12,598 / 39,030 (32.28%) | 12,424 / 39,294 (31.62%) | 31.56% |
| Made field goals per trip | 11,194 / 41,245 (27.14%) | 11,231 / 39,030 (28.78%) | 11,557 / 39,294 (29.41%) | |

Touchdowns per trip fell 0.84 percentage points in the projected pair, with a decline in all six careers and a paired 95% percentile interval of −1.20 to −0.50 points. The scrimmage-snap rate fell 0.82 points (−1.21 to −0.45). The intervals resample whole careers with replacement over all 46,656 ordered samples. The candidate closes part of the gap and remains 2.23 points above the NFL scrimmage-snap rate.

| Yards from goal | Public completions / end-zone targets | Projected control | With breakup | Paired change, percentage points | NFL |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1–5 | 4,035 / 6,732 (59.94%) | 3,730 / 6,131 (60.84%) | 3,544 / 6,242 (56.78%) | −4.06 [−5.19, −2.73] | 45.88% |
| 6–10 | 1,649 / 2,873 (57.40%) | 1,525 / 2,663 (57.27%) | 1,481 / 2,764 (53.58%) | −3.68 [−5.75, −1.56] | 34.55% |
| 11–20 | 1,092 / 2,811 (38.85%) | 979 / 2,546 (38.45%) | 1,131 / 2,791 (40.52%) | +2.07 [+0.42, +4.56] | 30.48% |
| 21–35 | 768 / 2,554 (30.07%) | 746 / 2,451 (30.44%) | 762 / 2,471 (30.84%) | +0.40 [−1.47, +2.87] | 26.26% |

End-zone interceptions from the 1–5 moved from 92 in 6,131 throws to 81 in 6,242 (−0.20 points, interval −0.50 to +0.16). From the 6–10 they moved from 55 in 2,663 to 57 in 2,764, with the rate at 2.06% in both arms. The [12,000 paired first snaps](https://github.com/MPags02/sunday-personnel/actions/runs/47567973589) verify the direct pass-resolution effect. Once complete drives diverge, later field positions and throws can differ, including in the 11–20 band above.

The rollup verified all 24 seed-season pairs per arm and reconciled the visit outcomes and touchdown types in each season. The restarted observer counts the projected aborted quarterback snap as a scrimmage play. This report adds no gameplay or release queue changes.
