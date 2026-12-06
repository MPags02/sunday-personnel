# Which field-goal choices depend on the reliability premium (#436)

The [same-draw trace](https://github.com/MPags02/sunday-personnel/actions/runs/47654487623) reproduced the prior released engine's 64 seasons and 17,408 regular-season games. All 64 original output records matched exactly after dropping the two new trace fields. In the trace the original kick still happened. For an attempted long fourth-down field goal reached through the normal field-position decision, the observer recalculated that same decision with the reliability premium removed and the same random draw. Kicker accuracy, range, kick-versus-punt rules, and the independent late-clock choices were held fixed. [Prior fourth-down and NFL reference](https://github.com/MPags02/sunday-personnel/blob/f01e90fa1053352d196725a8667d97cdc630c57d/Tools/Experiments/SeasonRecordVolume/record-leading-kick-opportunities.md)

| Kick distance | All fourth-down attempts | Eligible for recalculation | Switch to offense | Switches among all 64 leader clubs | Switches among the 13 record-leading clubs |
| --- | ---: | ---: | ---: | ---: | ---: |
| Under 30 | 15,548 | 11,588 | 1,803 | 86 | 15 |
| 30–39 | 15,388 | 12,537 | 1,083 | 45 | 11 |
| 40–49 | 18,621 | 15,458 | 442 | 17 | 1 |
| 50–59 | 14,465 | 11,102 | 40 | 2 | 1 |
| 60–69 | 627 | 100 | 0 | 0 | 0 |
| Total | 64,649 | 50,785 | 3,368 | 150 | 28 |

Among record-leading clubs, the premium accounted for 26 of the 28 switches inside 40 yards. From 40–59, it changed only two of their 360 fourth-down attempts across 13 seasons, or 0.15 per club-season. Those clubs averaged 7.69 attempts per season above the league NFL reference in that distance band. In the extreme season with 63 makes on 67 attempts, five original kicks would have become offensive plays on the same draws. All five came from inside 40 yards.

Removing the premium would mainly change short field goals and explains little of the measured long-range attempt gap. The trace concerns decisions on the original snaps. A changed play would alter subsequent drives, so the result supplies neither a new season record count nor a new scoring estimate. Keep the existing decision rule and use the distance and opportunity comparison after the separate #402 rules land. [Issue #436](https://github.com/MPags02/sunday-personnel/issues/436)
