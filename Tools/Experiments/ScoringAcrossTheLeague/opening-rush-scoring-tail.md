# Opening-season scoring after the published rush update

The released rush engine cut opening-year seasons below 200 points from 186 to 102 across 48 paired calendars. The lowest-scoring quarter of opening offenses still accounts for 73 of those 102 seasons. The remaining tail includes 98 rival club-seasons and four GM club-seasons.

| Cohort | Points per club-game, before → after | Paired change [95% interval] | Club-seasons under 200 | Club-seasons under 236 |
| --- | ---: | ---: | ---: | ---: |
| Matched, 24 calendars | 18.644 → 20.683 | +2.040 [+1.818, +2.239] | 96 → 46 | 174 → 104 |
| Held out, 24 calendars | 19.035 → 21.083 | +2.047 [+1.859, +2.237] | 90 → 56 | 160 → 108 |

Each cohort contributes 6,528 games and 768 club-seasons per engine. The paired intervals resample full calendar pairs. The audit reconciles every scheduled score with club totals and preserves identical schedules, GM clubs, and opening offensive grades. Each quartile contains the same eight clubs per season before and after.

| Opening offense quartile | Matched under 200 | Held out under 200 | Combined entrants under 200 | Combined exits |
| --- | ---: | ---: | ---: | ---: |
| Lowest | 65 → 31 | 60 → 42 | 15 | 67 |
| Second | 25 → 12 | 23 → 11 | 6 | 31 |
| Third | 5 → 2 | 6 → 3 | 3 | 9 |
| Highest | 1 → 1 | 1 → 0 | 1 | 2 |

The first week improved by 1.664 points per club-game [+0.766, +2.497] in the matched cohort and by 2.445 [+1.573, +3.341] in the held-out cohort. The teams logged no regular-season trades in week one. Scoring had already diverged by then, with 765 of the 768 opening scorelines changing across the two cohorts. The control is commit `cc15086c` and the replay is commit `88a531fe`. This comparison covers the intervening release changes together.

The possession detail comes from the 17 featured games per calendar, with 408 games per cohort and engine. Among lowest-quartile offenses in those games, the share of possessions ending in a punt fell from 51.4% to 47.6% in the matched cohort and from 50.5% to 47.6% in the held-out cohort. Matched early-down yards per snap rose from 3.99 to 4.29. The held-out sample went from 4.27 to 4.25. Red-zone touchdown rates went from 52.0% to 50.1% and from 53.7% to 52.5%, respectively.

Tidewater in calendar `813884` remains the lowest-scoring example in the matched set. The GM club improved from 33 to 60 points. The held-out minimum moved from 62 points for Fox River in calendar `914512` to 98 points for Laurel City in calendar `914355`. These calendars and the rival-club counts give #123 concrete cases for the remaining tail.

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/48290022241) used four [pinned baseline ledgers](https://github.com/MPags02/sunday-personnel/actions/runs/48145968106). All eight ledger ZIPs and the report ZIP matched their SHA-256 digests. The [original reducer and workflow](https://github.com/MPags02/sunday-personnel/commit/aa80aa625bda9e631d09ecf222a69922d21dacbc) rebuilt the hosted report byte for byte. A separate pass through the schedules recovered point totals of 243,415 → 270,043 for the matched cohort and 248,524 → 275,255 for the held-out cohort. [The six-season league scoring report](https://github.com/MPags02/sunday-personnel/blob/5568945c3b8b4e198935cbeb1ca2472569de364e/Tools/Experiments/ScoringAcrossTheLeague/released-rush-scoring.md) covers a separate adjacent-release comparison.
