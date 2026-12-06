# Field-goal opportunities for record-leading kickers (#436)

The [full replay](https://github.com/MPags02/sunday-personnel/actions/runs/47651091612) observed 64 league seasons and 17,408 regular-season games on released `387877a2`. It reconciled the gamebook attempts and makes to the official season counters in each season. The benchmark applies the same rules to 1,359 regular-season games in the 2021–25 [nflverse play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp), selecting one made-field-goal leader and his primary club each year.

The latest simulation crossed the field-goal record 13 times, up from 12 in the [prior released replay](https://github.com/MPags02/sunday-personnel/blob/5333fe86050db4431ecfb87868e26d86c9b5d69b/Tools/Experiments/SeasonRecordVolume/released-personnel-record-results.md). The passing-yard, receptions and receiving-yard records were crossed in zero, five and one seasons, respectively.

| Measure per leader's season | NFL leaders | Simulation leaders | Simulated leaders with over 44 makes |
| --- | ---: | ---: | ---: |
| Seasons | 5 | 64 | 13 |
| Kicker's median attempts | 43 | 47 | 52 |
| Kicker's median makes | 40 | 42 | 47 |
| Kicker's pooled make rate | 91.67% | 89.96% | 90.82% |
| Primary club's fourth downs inside 60-yard range | 53.00 | 55.56 | 58.15 |
| Expected fourth-down attempts at NFL league rates | 34.38 | 35.70 | 37.77 |
| Actual fourth-down attempts | 39.60 | 43.44 | 49.08 |
| Actual attempts above the NFL-rate estimate | 5.22 | 7.74 | 11.30 |
| Earlier-down attempts | 4.40 | 3.89 | 3.69 |

Expected attempts apply the NFL league's fourth-down kick rate in each distance, yards-to-go and clock-and-score group to the chosen club's measured fourth downs. Every fourth-down group in these samples had an NFL rate. The simulation's leading clubs attempted 3.84 more fourth-down kicks per season than the NFL leaders' clubs. About 1.32 came from more opportunities or a different situation mix, and 2.52 came from the larger gap between actual attempts and the NFL-rate estimate. Earlier-down attempts were lower. The comparison describes selected leaders from five NFL seasons and 64 simulated seasons.

Record-setting simulated clubs attempted 7.69 more fourth-down kicks per season from 40–59 yards than the league reference would predict for their situations. Of that, 5.82 came from the 50–59 band. The extreme season was seed 64512, season 12. Its kicker made 63 of 67 attempts, including 19 of 22 from 50–59. The club tried 66 fourth-down kicks, against 47.74 expected at the NFL league's rates, and made one earlier-down attempt.

Use this replay to check the selected-kick frequency after the existing #402 range work lands. Revisit fourth-down defaults if the excess persists. The comparable kicker accuracy across the selected groups puts more weight on attempt volume. [Issue #436](https://github.com/MPags02/sunday-personnel/issues/436)
