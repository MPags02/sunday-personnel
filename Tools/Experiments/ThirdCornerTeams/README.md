# Third-corner special-teams replay

Golden Gate hires Rory Okoro as its defensive coordinator in seed 76214. Keep both teams' players, coaches, opponents and game seeds fixed, then move the final defensive base preference across the 62% CB starter threshold. Record CB3 Luca Anderson's actual defensive and special-teams workload across all 17 scheduled games.

At 32 replicates per fixture, the original simulator on `4209d25` produced the following counts. Each column contains 544 complete games.

| Luca Anderson | 61.9% preference | 62.1% preference |
|---|---:|---:|
| Defensive scrimmage results | 25,008 | 25,009 |
| Total special-teams snaps | 9,851 | 150 |
| Punt participation | 4,990 | 1 |
| Kickoff participation | 4,734 | 17 |
| Punt coverage stops under 10 yards | 444 | 0 |
| Games with zero special-teams snaps | 0 | 491 |

The scrimmage count excludes spikes, kneels and penalties and counts the individual on the actual unit. Special-teams snaps come from the recorded player ledger and include applicable kicks and tries. Injuries during a match can change the assignments. The test never changes the GM depth chart.

```sh
swiftc -O -whole-module-optimization $(find Sources/PersonnelCore -name '*.swift') Tools/Experiments/ThirdCornerTeams/main.swift -o third-corner
./third-corner 32 output.json
```
