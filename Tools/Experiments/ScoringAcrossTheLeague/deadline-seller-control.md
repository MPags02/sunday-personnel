# Scoring control for the deadline seller desk (#123)

Omitting the Week 8–9 seller desk reproduced every pre-release scoreline and player-movement journal in the 48 matched opening calendars. The disabled arm otherwise used the released engine. Compared with that control, the release changed 7,711 of 13,056 scorelines and increased the number of club seasons below 236 points from 215 to 244.

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47680728704) compares the [pre-release and released calendars](trade-batch-results.md) with one new arm on released engine `9b3b3638`. The new arm leaves the existing buyer desk and the other five released trade changes in place and omits one scheduled call. All three arms use the same schedules, opening grades and GM clubs. The new arm repeats the first calendar in each cohort and matches its previous run exactly. Weeks 1–7 match in all three arms. All club points reconcile to the 272 official scores in each calendar. All 48 disabled-arm observer records also match the archived pre-release records, including the featured-game scoring observations.

## League scoring and the low-scoring tail

| Cohort | Setup | Points per club-game | Seasons below 236 | Seasons below 200 | Trades in Week 8 | Trades in Week 9 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Original | Pre-release | 19.958 | 107 | 56 | 68 | 0 |
| Original | Released | 20.221 | 121 | 54 | 290 | 259 |
| Original | Seller desk omitted | 19.958 | 107 | 56 | 68 | 0 |
| Independent | Pre-release | 20.330 | 108 | 56 | 67 | 0 |
| Independent | Released | 20.465 | 123 | 60 | 283 | 247 |
| Independent | Seller desk omitted | 20.330 | 108 | 56 | 67 | 0 |

Each cohort contains 768 club seasons. Removing the desk lowers scoring by 0.263 points per club-game in the original cohort (95% paired interval −0.451 to −0.110) and 0.135 in the independent cohort (−0.281 to +0.014). The original report supplies the NFL scoring reference range of 21.77–23.01 points per club-game.

## Fixed seller-only group

| Cohort | Group defined on the released arm | Club seasons | Week 8 onward, points per club-game with desk omitted → released | Seasons below 236 with desk omitted → released |
| --- | --- | ---: | ---: | ---: |
| Original | Seller only | 271 | 16.892 → 16.250 | 71 → 89 |
| Original | Seller only, lowest opening-offense quartile | 102 | 14.132 → 13.408 | 48 → 58 |
| Independent | Seller only | 262 | 17.433 → 16.316 | 70 → 90 |
| Independent | Seller only, lowest opening-offense quartile | 102 | 14.525 → 13.615 | 49 → 59 |

The [same seller-only groups](deadline-scoring-tail.md) are retained in both arms. The control measures the complete seasonal effect of enabling the desk, including subsequent roster and opponent changes. Attribution to an individual player requires a replay holding the rest of the roster, the opponents and the game draws fixed.

The [report script](deadline-seller-control.py) rebuilds the original comparison and all three arms from the twelve fixture and journal artifacts. The [machine-readable report](deadline-seller-control.json) was reproduced byte for byte.

The hosted report SHA-256 is `414ad39c5487d05163ff404c0e80c0495036d8edfac171128d560d19d7122eaa`.
