# Coordinator tenure and punt field position

The two saved careers cover 25 seasons under seed 84217 and 20 under seed 41827. Every original special-teams coach stayed in place. The review found an affordable alternative for Golden Gate’s punt unit and an equally feasible switch that would have hurt Silver Basin when backed up. [Career findings and season records](https://github.com/MPags02/sunday-personnel/issues/133)

The Python audit reads a normal career save, prints the appointments by role, follows the original employees, and compares net punt yards with the game's field-position expectation. A season’s rank includes teams with at least 35 punts. Coaching, the punter, the return teams and field position all affect those results. Select a club and use `--export` to save the active roster, its 17 scheduled opponents, its current coordinator and the first available coordinator with a different punt preference who fits the staff budget.

```text
python -B Tools/Experiments/CoordinatorCareers/study.py 25-year.career --club 28 --export golden-gate.plist
CoordinatorCareers golden-gate.plist golden-gate.json
```

Compile `main.swift` against a testable PersonnelCore module. It plays identical fourth-and-12 situations with each staff instruction, at five locations, against every opponent, using 60 matching seeds per opponent and spot. The offense, defense, specialist, opponent, roster order, score and clock stay fixed within each pair. The output records receiving possessions, touchdowns and retained kicks separately. Divide `totalStart` by `receivingDrives` for the opponent’s average starting yard line. The values below come from the ending rosters replayed against that season’s opponents. Historical weekly rosters may differ.

| Kick from own 25 | Incumbent opponent start | Available replacement | Replacement opponent start |
| --- | ---: | --- | ---: |
| Golden Gate, 2050 | 31.17 | Justin Hale | 27.36 |
| Silver Basin, 2050 | 30.15 | Franklin Austin | 32.00 |
| Cascade Ridge, 2045 | 35.03 | Kendall Flores | 33.64 |
| Port Union, 2045 | 28.46 | Carlos Gao | 30.78 |

Each cell used 1,020 punts. From the opponent’s 44, Golden Gate’s corresponding figures were 10.87 and 10.93. The more suitable choice can change with the punting location. These experiments cover one of a special-teams coach’s duties. [Tennessee’s actual coordinator appointments](https://www.tennesseetitans.com/team/transactions/2025)
