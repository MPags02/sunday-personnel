# Kicking volume after the roster and distance changes

The two-arm study compares the exact #408 tree `4242f020` with the same source plus the queued #402 commits at `4139d8bc`. Four matched careers each cover four regular seasons, or 4,352 games per arm. The observer reconciled field-goal attempts and makes in the gamebooks to the official season counters. The queued #402 source belongs to Claude and has its own Mac release gate. [Hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47596297317)

| Seasonal measure | With #408 | With #408 and #402 |
| --- | ---: | ---: |
| Median high-volume club's attempts | 46.5 | 44 |
| Median made-field-goal leader's attempts | 45 | 43 |
| Median made-field-goal leader's makes | 40 | 38.5 |
| Highest single-season field goals | 45 | 43 |
| League seasons with more than 44 makes by one kicker | 1 of 16 | 0 of 16 |
| All field-goal attempts | 16,225 | 15,518 |
| All field goals made | 13,806 | 13,329 |

| Distance (yards) | Attempts with #408 | Attempts with #408 and #402 | Made with #408 | Made with #408 and #402 |
| --- | ---: | ---: | ---: | ---: |
| 30–39 | 3939 | 4090 | 93.50% | 92.47% |
| 40–49 | 4569 | 4488 | 81.05% | 81.15% |
| 50–59 | 3372 | 2829 | 68.18% | 70.38% |
| 60–69 | 290 | 192 | 46.21% | 29.69% |

At 50–59 yards, the attempt rate among logged fourth downs fell from 42.98% to 36.49%. The observer identified 6,943 and 6,960 such fourth downs, respectively, excluding earlier downs from both sides of that comparison. The make rate among attempts rose by 2.20 percentage points. The distance groups describe the kicks selected by each engine, so they also reflect which kickers and situations attempt a kick. The 44-make threshold is the one used for #436. One crossing in sixteen seasons gives limited precision about the tail. The earlier #402 comparison similarly reduced high-volume club attempts on the previous roster source. [Earlier comparison and historical NFL reference](https://github.com/MPags02/sunday-personnel/blob/139f53accb0afa6f460dd0f1cfbdbdc11df0a3a4/Tools/Experiments/SeasonRecordVolume/queued-402-report.md)
