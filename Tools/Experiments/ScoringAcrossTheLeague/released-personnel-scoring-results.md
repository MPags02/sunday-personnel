# Opening-season scoring after the personnel releases (#123)

The [latest completed replay](https://github.com/MPags02/sunday-personnel/actions/runs/47644453126) used public [`10686853`](https://github.com/MPags02/sunday-personnel/commit/10686853c0b4808125685fc0cd4dc210e2f0aa9d). It used the same 24 original and 24 independent seeds as the [previous released-engine comparison](https://github.com/MPags02/sunday-personnel/blob/950ccc247c5d143e4db1b78ee6d7315153279078/Tools/Experiments/ScoringAcrossTheLeague/released-48907726-scoring.md) at `48907726`. The two repeated calendars matched exactly. The schedules cover 13,056 games and 1,536 club-seasons, with 816 featured games supplying the detailed drive measures. This comparison includes all releases between the two commits.

| Metric | Original seeds, previous | Original seeds, latest | Independent seeds, previous | Independent seeds, latest |
| --- | ---: | ---: | ---: | ---: |
| Points per club-game | 20.58 | 20.04 | 21.07 | 20.53 |
| Club-seasons below 200 points | 41 | 46 | 32 | 47 |
| Club-seasons below 236 points | 102 | 114 | 88 | 101 |
| Tenth-percentile season points | 224 | 215 | 232 | 224 |
| Lowest season points | 61 | 76 | 109 | 110 |
| Featured first- and second-down yards per snap | 4.80 | 4.73 | 4.90 | 4.86 |
| Featured red-zone drives per club-game | 2.96 | 2.96 | 3.03 | 2.92 |
| Featured red-zone touchdown conversion | 60.32% | 57.46% | 58.11% | 57.88% |

Average scoring fell by 0.54 points in each cohort. The paired 95% intervals were −0.75 to −0.34 and −0.71 to −0.37 points per club-game. Intervals resample the 24 paired calendars in each cohort. The low-scoring tail grew from 73 to 93 club-seasons below 200, even as the single lowest total rose from 61 to 76. Across both cohorts, 48 matched club-seasons entered the under-200 group and 28 left it. The eight weakest opening offenses per league in the previous release account for 16 of the 20 net additions.

Keep the same cohort and fixed earlier ranks for the next release check. In the original cohort, featured red-zone access was flat and conversion fell by 2.86 percentage points. In the independent cohort, teams reached the red zone 0.11 fewer times per game and converted at a similar rate. The featured early-down gains declined in both cohorts. The cases below 200 still warrant individual roster and drive inspection before a product change. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
