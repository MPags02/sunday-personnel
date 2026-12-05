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

## Queue replay with the subsequently held b125c

The [three-arm hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47522176381) completed 6,528 games per version. It used the replayable predecessors at #382’s queue slot on the b125c candidate. Control and deflection passed the existing pressure and passing-film checks. Mac b125c later stopped at its backed-up quick-game test. These calendars show the effect on that projection. The [separate replay](https://github.com/MPags02/sunday-personnel/actions/runs/47523151921) measures the same deflection on the updated queue source.

| Version | TD per drive with a red-zone snap | End-zone completions 1–5 | End-zone completions 6–10 | End-zone interceptions 1–5 | Points per team-game |
| --- | ---: | ---: | ---: | ---: | ---: |
| Before #382 | 64.34% | 59.10% | 58.95% | 2.54% | 23.94 |
| After #382 | 63.98% | 60.22% | 57.88% | 2.44% | 23.70 |
| After #382 and #386 | 63.64% | 56.26% | 53.12% | 2.39% | 23.80 |

On this stack #382 reduced the touchdown rate by 0.35 percentage points. The six-career paired bootstrap interval was −1.08 to +0.42. Adding the deflection reduced it another 0.34 points, with an interval of −1.00 to +0.35. Short end-zone completions fell by 3.96 points at the 1–5 and 4.76 at the 6–10. The 1–5 interception rate moved from 2.44% to 2.39%. The existing NFL comparison has a 57.11% red-zone drive touchdown rate. The remaining gap calls for drive-level diagnosis after the current queue replay.

## Queue sensitivity with b125c removed

The [second queue replay](https://github.com/MPags02/sunday-personnel/actions/runs/47523151921) completed 6,528 matched games in each arm. Both pressure and passing-film jobs passed. This projection excludes b125c and includes the b136 candidate that later stopped at the Mac core gate. The short-yardage change is present in both arms.

| Version | TD per drive with a red-zone snap | End-zone completions 1–5 | End-zone completions 6–10 | End-zone interceptions 1–5 |
| --- | ---: | ---: | ---: | ---: |
| Short-yardage control | 63.97% | 60.16% | 58.24% | 2.59% |
| With the deflection | 63.49% | 55.54% | 53.26% | 2.73% |

The drive touchdown rate fell 0.48 percentage points. The interval from resampling the six matched careers was −1.31 to +0.39 points. The 1–5 and 6–10 end-zone completion rates again fell by about five points. The short 1–5 interception rate increased by 0.14 points while the 6–10 rate fell from 2.83% to 2.42%. Passing touchdown rates per dropback at both 11–20 and 21–35 moved by less than 0.02 points.

| Version | All red-zone trips | Pass TD per trip | Designed-run TD per trip | Scramble TD per trip | Field goal per trip |
| --- | ---: | ---: | ---: | ---: | ---: |
| Short-yardage control | 44,564 | 35.74% | 25.41% | 1.50% | 25.43% |
| With the deflection | 44,412 | 34.93% | 25.83% | 1.44% | 25.97% |

The share of trips ending in a passing touchdown fell by 0.82 points. Designed-run touchdowns rose by 0.42 points and made field goals rose by 0.54. The target-level gain leaves a drive-level gap versus the NFL’s 57.11% rate after a red-zone scrimmage snap. Keep the deflection available and reassess on the published #382 source before release.
