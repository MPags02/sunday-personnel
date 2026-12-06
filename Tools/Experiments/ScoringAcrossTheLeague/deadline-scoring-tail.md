# Scoring by deadline trade role (#123)

Seller-only clubs account for the increase in sub-236 seasons after the trade release. Across the 48 calendars, 63 seller-only clubs fell below 236 and 25 rose past it, a net increase of 38. The other groups together had nine fewer sub-236 seasons. Twenty of the seller-only group's 38 net additions came from the lowest opening-offense quartile. The league-wide increase was smaller below 200, where 112 club seasons became 114.

The analysis reuses the same 24 original and 24 independent matched calendars from the [published scoring replay](trade-batch-results.md). Each arm had 13,056 fixtures. Weeks 1–7 match exactly, so the points comparison begins in Week 8. Thresholds apply to complete 17-game seasons and are strict. The lowest opening-offense group is the eight clubs in each calendar with the lowest unchanged opening offensive grade.

Club roles describe the extra Week 8–9 trade records on the released engine. A record identifies the week, buyer, seller and players moved in each direction. All observed before records were also present after. Some clubs with no extra record still traded in both arms. The released engine added 481 records in the original cohort and 463 in the independent cohort.

## All clubs

| Cohort | Role | Club seasons | Points per club-game, Week 8 onward, paired change [95% interval] | Seasons below 236, before → after | Entered / left below 236 | Seasons below 200, before → after |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Original | Buyer only | 233 | +1.85 [+1.23, +2.49] | 2 → 0 | 0 / 2 | 1 → 0 |
| Original | Seller only | 271 | -0.64 [-1.03, -0.23] | 71 → 89 | 31 / 13 | 43 → 43 |
| Original | Buyer and seller | 60 | +0.64 [-0.29, +1.67] | 0 → 0 | 0 / 0 | 0 → 0 |
| Original | No extra trade | 204 | +0.20 [-0.23, +0.61] | 34 → 32 | 9 / 11 | 12 → 11 |
| Original | All clubs | 768 | +0.43 [+0.18, +0.75] | 107 → 121 | 40 / 26 | 56 → 54 |
| Independent | Buyer only | 237 | +2.12 [+1.69, +2.54] | 4 → 3 | 2 / 3 | 0 → 0 |
| Independent | Seller only | 262 | -1.12 [-1.49, -0.73] | 70 → 90 | 32 / 12 | 41 → 43 |
| Independent | Buyer and seller | 46 | -0.26 [-1.34, +0.71] | 0 → 0 | 0 / 0 | 0 → 0 |
| Independent | No extra trade | 223 | -0.11 [-0.69, +0.49] | 34 → 30 | 6 / 10 | 15 → 17 |
| Independent | All clubs | 768 | +0.22 [-0.02, +0.46] | 108 → 123 | 40 / 25 | 56 → 60 |

## Clubs in the lowest opening-offense quartile

| Cohort | Role | Club seasons | Points per club-game, Week 8 onward, paired change [95% interval] | Seasons below 236, before → after |
| --- | --- | ---: | ---: | ---: |
| Original | Buyer only | 25 | +2.43 [+0.39, +4.17] | 0 → 0 |
| Original | Seller only | 102 | -0.72 [-1.36, -0.13] | 48 → 58 |
| Original | Buyer and seller | 7 | +1.52 [-0.11, +2.94] | 0 → 0 |
| Original | No extra trade | 58 | +0.56 [-0.24, +1.37] | 22 → 21 |
| Original | All clubs in quartile | 192 | +0.16 [-0.33, +0.64] | 70 → 79 |
| Independent | Buyer only | 28 | +2.79 [+0.79, +4.82] | 2 → 3 |
| Independent | Seller only | 102 | -0.91 [-1.66, -0.12] | 49 → 59 |
| Independent | Buyer and seller | 3 | -2.68 [-4.60, +0.60] | 0 → 0 |
| Independent | No extra trade | 59 | +0.72 [-0.27, +1.54] | 22 → 21 |
| Independent | All clubs in quartile | 192 | +0.10 [-0.56, +0.78] | 73 → 83 |

Starting in Week 8, seller-only clubs recorded 197 more team-games below 12 points across both cohorts. Buyer-only clubs recorded 168 fewer. The 95% intervals resample entire matched calendars and divide total point changes by total relevant club-games.

These differences are grouped by trades that occurred during the season. They measure where scoring changed across the released batch. Assigning the difference to the players who moved requires replays that hold the rest of the roster, the opponents and the game draws fixed.

The [analysis script](deadline-scoring-tail.py) first rebuilds the original comparison from the archived inputs and then reconciles each group to the published thresholds. [Grouped results](deadline-scoring-tail.json) include the game counts, points and both directions of each threshold crossing.
