# Red-zone replay on the released pressure engine

The [paired run](https://github.com/MPags02/sunday-personnel/actions/runs/47469667126) ran 6,528 regular-season games per arm using six matching careers and four seasons. The control was released `e35b125f`. The comparison adds queued #382 at `1f6dd9cf`. The [focused suite](https://github.com/MPags02/sunday-personnel/actions/runs/47469667126/job/145514923693) passed all 19 short-yardage and unchanged pressure-reference tests.

| Measure | Released #292 | With #382 | NFL 2021–24 |
| --- | ---: | ---: | ---: |
| Red-zone trips per drive | 30.60% | 30.42% | 30.62% |
| Touchdowns per trip | 61.94% | 61.61% | 55.78% |
| Touchdowns per drive with a red-zone snap | 63.36% | 63.06% | 57.11% |
| Passing touchdowns per trip | 38.19% | 37.82% | 31.56% |
| Designed run touchdowns per trip | 22.92% | 23.01% | 22.43% |
| All offensive touchdowns per drive | 23.46% | 23.11% | |

The [earlier comparison](README.md) documents the NFL play-by-play fields and matching red-zone definitions. The change in touchdown rate per trip was −0.32 points overall. Across the six careers it ranged from −1.33 to +0.51 points.

| Yards from goal | #382 TD on dropback | NFL | #382 completions per end-zone target | NFL |
| --- | ---: | ---: | ---: | ---: |
| 1–5 | 50.64% | 42.60% | 59.28% | 45.88% |
| 6–10 | 30.66% | 25.49% | 58.76% | 34.55% |
| 11–20 | 11.51% | 11.81% | 43.66% | 30.48% |
| 21–35 | 4.35% | 4.33% | 32.15% | 26.26% |

From the 1–5, the #382 arm completed 65.38% of 2,773 throws to the front of the end zone with fewer than six air yards. It charted a defender reaching the catch point on 2.31% of those throws. The same part of the field drew 1,922 attempts with at least six air yards, with 60.25% completed and a defender at the catch point on 2.13%. The back of the end zone drew 3,817 attempts, with 54.36% completed and a defender arriving on 23.47%. From the 6–10, 4,001 front-half targets accounted for most end-zone throws, with 59.24% completed and 18.40% with a charted arrival.

The catch-point experiment uses equal matchups and throw seeds to measure the effect of letting a marker reach a short end-zone throw when the existing distance and position tests say he is in range. Both the released pressure accounting and the current call and target rules stay in use for that comparison. Repeat the drive results on released #382 before proposing a change.
