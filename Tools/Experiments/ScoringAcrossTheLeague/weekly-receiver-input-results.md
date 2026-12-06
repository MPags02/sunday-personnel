# Which receiver changes account for the low-scoring clubs (#123)

The [receiver-input replay](https://github.com/MPags02/sunday-personnel/actions/runs/47666474827) reproduces all 64 arms from the [prior skill-position replay](weekly-skill-position-results.md) for each club, engine, and opponent context. The original game results and omitted fixtures agree exactly. The expanded replays use four independent WR inputs across the same backgrounds. The 64 or 66 fixtures in each comparison remain eligible across all 512 expanded arms.

Players shared across snapshots must match ID, name, and age. Ratings and tendencies, kickoff injury status, and the order among shared receivers can then move independently. A receiver found on only one roster brings his recorded ratings, injury status, and place in that roster with him. The membership effect therefore includes the qualities of players who enter or leave the roster.

| Engine | Opponent and draw | Shared fixtures | WR membership | Shared ratings and tendencies | Shared health | Shared depth order | All WR changes |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Earlier | Earlier | 64 | +2.33 [+1.48, +3.15] | −0.02 [−0.12, +0.07] | +0.11 [−0.07, +0.32] | 0.00 | +2.42 [+1.56, +3.28] |
| Earlier | Later | 66 | +1.93 [+1.47, +2.42] | +0.13 [−0.03, +0.36] | −0.18 [−0.41, +0.02] | 0.00 | +1.87 [+1.29, +2.44] |
| Later | Earlier | 64 | +2.03 [+1.13, +2.88] | +0.04 [−0.01, +0.09] | +0.12 [−0.09, +0.39] | 0.00 | +2.18 [+1.29, +3.02] |
| Later | Later | 66 | +2.10 [+1.10, +3.04] | +0.01 [−0.02, +0.04] | +0.14 [−0.08, +0.38] | 0.00 | +2.25 [+1.25, +3.22] |

Effects are points per club per game when restoring an earlier input. The same weighted non-WR backgrounds are retained, and the WR contributions average over replacement orders. They add to the full WR swap before rounding. Brackets show paired 95% intervals from 6,000 resamples of weeks within each club. All paired depth-order estimates were zero in these fixture sets.

| WR membership change | Range across the four contexts |
| --- | ---: |
| Games below 12 points | −12.75 to −8.45 percentage points |
| Dropbacks with a WR target | +4.20 to +4.32 percentage points |
| Charted WR targets judged open | +4.38 to +4.95 percentage points |
| Pressured dropbacks | −2.83 to −2.35 percentage points |
| WR receiving yards per game | +18.15 to +22.74 |
| Combined grade of the first three healthy WRs | +9.81 to +10.12 |

The earlier receiver membership accounts for most of the previously measured WR scoring effect in each context. It raises the quality of the available depth chart and produces more targets and open receivers in these games. The pressure result captures changes in play selection, separation, and time in the pocket together. This comparison does not identify which personnel decisions removed or added the receivers.

The four clubs were selected for large scoring declines. Establish how their receiver groups changed through draft, retention, free agency, and lineup decisions before changing league-wide rules. The [analysis script](weekly-receiver-input-results.py) takes the extracted earlier 64-arm results directory and the new 512-arm results directory. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
