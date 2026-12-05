# Complete scoring calendars after the play-call release

[The completed run](https://github.com/MPags02/sunday-personnel/actions/runs/47481110046) reused the archived observer at `5f790cf8` on public b118 `952af5516def777a6707d387c6f5fbfea2364d6b`, including b161. It replayed 24 original and 24 independent calendars. Both first calendars repeated exactly. The two cohorts cover 13,056 complete regular-season games and 1,536 club-seasons. The drive charts use both offenses in the 17 featured games in each calendar. [Previous scoring study](https://github.com/MPags02/sunday-personnel/tree/5f790cf8/Tools/Experiments/ScoringAcrossTheLeague)

| Measure | Original seeds b98 | Original seeds b118 | Independent seeds b98 | Independent seeds b118 |
| --- | ---: | ---: | ---: | ---: |
| Points per team-game | 20.36 | 21.04 | 20.28 | 21.42 |
| Club-seasons below 200 | 32 | 21 | 44 | 32 |
| Club-seasons below 236 | 82 | 56 | 90 | 70 |
| Lowest club-season points | 112 | 102 | 100 | 84 |
| Tenth-percentile club-season points | 234 | 245 | 225 | 239 |

The count below 200 fell from 76 to 53, and the count below 236 fell from 172 to 126. The original cohort's lowest club was the Tidewater Ospreys with 102 points on seed 813884. The independent cohort's lowest club was the Redwood City Lynx with 84 points on seed 912942. The weakest opening quartile accounted for 46 of the 53 sub-200 seasons.

| Featured offense measure | NFL 2022–25 | Original seeds b118 | Independent seeds b118 |
| --- | ---: | ---: | ---: |
| Drives starting at own 20 or deeper | 24.9% | 27.7% | 28.1% |
| Yards per first- or second-down snap | 5.40 | 5.15 | 5.27 |
| Third-down snaps with 7 or more to go | 46.6% | 47.1% | 46.1% |
| Third-down conversions | 38.8% | 41.7% | 42.3% |
| Drives with a red-zone snap per team-game | 3.20 | 2.92 | 2.93 |
| TDs per drive with a red-zone snap | 56.8% | 61.7% | 62.0% |
| TDs per team-game on drives without a red-zone snap | 0.53 | 0.40 | 0.45 |
| Total offensive TDs per team-game | 2.35 | 2.20 | 2.27 |

The game starts more drives backed up and reaches the red zone about 0.27 to 0.28 fewer times per team-game than the archived NFL chart. Third-down distance is within about half a point of the NFL mix and third-down conversions are higher in both cohorts. Red-zone drive touchdown conversion is about five points higher, while touchdowns on other drives remain less frequent. Within the game, the weakest opening quartile had about 2.35 red-zone drives per featured game and the strongest had about 3.64.

[Reconciled scoring and chart counts](current-scoring.json) · [Comparison with the b98 simulation and archived NFL chart](current-scoring-comparison.json)
