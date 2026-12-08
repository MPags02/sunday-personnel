# Where scoring changed in the low-scoring teams

After the released personnel changes, **77 club seasons moved below 200 points** and **59 reached or cleared 200**. Teams that fell below the line averaged 3.93 fewer points per game. Passing touchdowns accounted for 1.54 points of that drop, rushing touchdowns for 1.02 and field goals for 0.78. The groups describe outcomes on either side of the threshold. [Original scoring report](released-personnel-scoring.md)

For the lowest opening-offense quartile, the mean scoring change was +0.214 points per game in the matched calendars and −0.243 in the held-out calendars. Both paired intervals span zero. Across those teams pooled, passing touchdowns added 0.124 points per game and rushing touchdowns lost 0.089. Changes in the number of pass attempts and carries explained most of those two shifts. Field-goal scoring changed by −0.008 points per game.

## Matched scoring components

Values are changes in points per club-game. Passing and rushing touchdowns count six points each, field goals three and extra points one. Other scoring is the difference between those recorded categories and the final club points. Volume and production per opportunity sum to the observed change in each category. They use the average of the two endpoint rates and opportunity counts. The paired intervals resample whole league calendars.

| Cohort | Opening offense quartile | Passing TD | Rushing TD | Field goals | Extra points | Other scoring | Total [95% interval] |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Matched | 1 | +0.158 | -0.059 | +0.101 | +0.013 | +0.001 | +0.214 [-0.247, +0.684] |
| Matched | 2 | +0.006 | -0.042 | -0.062 | -0.011 | +0.068 | -0.041 [-0.540, +0.471] |
| Matched | 3 | +0.493 | +0.180 | -0.013 | +0.104 | +0.048 | +0.813 [+0.351, +1.243] |
| Matched | 4 | +0.487 | -0.259 | -0.040 | +0.016 | -0.065 | +0.138 [-0.465, +0.746] |
| Held-out | 1 | +0.090 | -0.119 | -0.117 | -0.025 | -0.072 | -0.243 [-0.725, +0.273] |
| Held-out | 2 | +0.097 | -0.167 | +0.106 | +0.024 | +0.064 | +0.124 [-0.384, +0.619] |
| Held-out | 3 | +0.131 | -0.044 | +0.014 | +0.009 | -0.094 | +0.015 [-0.484, +0.505] |
| Held-out | 4 | +0.289 | +0.142 | -0.023 | +0.059 | +0.029 | +0.494 [+0.051, +0.985] |

| Lowest opening quartile | Opportunity volume | Production per opportunity | Total |
| --- | ---: | ---: | ---: |
| Passing TD | +0.091 | +0.033 | +0.124 |
| Rushing TD | -0.097 | +0.008 | -0.089 |
| Field goals | +0.000 | -0.008 | -0.008 |

| Club seasons crossing 200 points | Clubs | Passing TD | Rushing TD | Field goals | Extra points | Other scoring | Total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Moved below 200 | 77 | -1.540 | -1.018 | -0.782 | -0.392 | -0.202 | -3.933 |
| Reached or cleared 200 | 59 | +1.813 | +0.999 | +0.640 | +0.407 | +0.136 | +3.994 |

Club seasons under 200: 164 → 182.

This analysis uses all 48 paired starting calendars. The [reducer](released-personnel-tail.py) takes the folder of unpacked artifacts as its argument. It verifies fixture identities and club point totals and retains the original opening-strength groups. All eight inputs match their digests in the original report. The personnel release changed multiple play-calling inputs together, and these components describe the combined result.
