# Red-zone touchdown review for #386

The [paired replay](https://github.com/MPags02/sunday-personnel/actions/runs/47468105403) ran six matched careers through four regular seasons. Each arm covered 6,528 games. Control uses public `42dc987f`. The second arm uses `0abd2951`, the queued #382 short-yardage change. The NFL comparison covers all 1,087 regular-season games from 2021 through 2024 using the [nflverse play-by-play files](https://github.com/nflverse/nflverse-data/releases/tag/pbp). The compact counts include the NFL source hashes.

| Measure | Public control | With #382 | NFL |
| --- | ---: | ---: | ---: |
| Trips per drive | 29.52% | 29.37% | 30.62% |
| Touchdowns per trip | 60.46% | 60.59% | 55.78% |
| Touchdowns per drive with a red-zone scrimmage snap | 61.91% | 62.11% | 57.11% |
| Pass touchdowns per trip | 37.92% | 38.04% | 31.56% |
| Designed-run touchdowns per trip | 21.78% | 21.70% | 22.43% |
| Scramble touchdowns per trip | 0.75% | 0.85% | 1.68% |

A trip includes reaching the 20 at the start of a recorded snap, penalty or kick. The scrimmage-only rate uses the same condition for both the numerator and denominator. The short-yardage preview moved trip touchdown rate by +0.13 percentage points. Individual career changes ranged from −0.82 to +0.92. Rushing touchdowns per trip were close to the NFL rate in both arms.

| Yards from goal | #382 end-zone targets per charted throw | NFL | #382 completions per end-zone target | NFL | #382 touchdown on dropback | NFL |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1–5 | 66.58% | 72.44% | 59.64% | 45.88% | 51.04% | 42.60% |
| 6–10 | 33.69% | 48.31% | 58.53% | 34.55% | 31.42% | 25.49% |
| 11–20 | 11.36% | 24.78% | 44.45% | 30.48% | 11.29% | 11.81% |
| 21–35 | 5.35% | 7.25% | 31.04% | 26.26% | 4.04% | 4.33% |

The dropback rates include scrambles. End-zone targets have measured air yards at least equal to the distance to the goal line. NFL play-by-play provides the same endpoint test with its own target charting and does not grade an open window. Conversion of end-zone throws accounts for more of the close-range gap than selection frequency. The 11–35-yard dropback touchdown rates give a control for the compressed-field diagnosis. Repeat the possession and throwing splits once #382 reaches public main.
