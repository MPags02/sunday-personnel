# Big nickel on the current Mac release projection

The replay compares `fa0e3bff` with the existing #421 patch at `cd55c928`. The projected queue starts with #408 and includes b172, b108c and b173 before #421. It treats b170 and b171 as held after both stopped in the cherry-pick rehearsal. The batches before #421 still have their own Mac gates. [GitHub Actions replay](https://github.com/MPags02/sunday-personnel/actions/runs/47595898786)

Each version ran 2,176 regular-season games across the same eight seeds, split evenly between the original matched and held-out cohorts. The replay checked eleven distinct defenders on every counted snap and the actual safety, two boundary corners and two high safeties on every recorded big-nickel snap. The third-player share ranks defenders within each club-game. [Original methods and NFL samples](https://github.com/MPags02/sunday-personnel/blob/5597442d0bc32fffecd54c5be9d52520e25ec6a3/Tools/Experiments/BigNickel/README.md)

| Measure | Before #421 | With #421 | NFL sample |
| --- | ---: | ---: | ---: |
| Third corner | 80.08% | 64.67% | 58.33% |
| Third safety | 12.53% | 29.73% | 28.47% |
| Two most-used corners, combined | 193.16% | 192.55% | — |
| Two most-used safeties, combined | 191.36% | 191.95% | — |
| Safety in slot among nickel snaps against two tight ends | 0.00% | 40.22% | 34.11% |
| Safety in slot among nickel snaps against three receivers | 0.00% | 23.40% | 16.15% |
| Sacks per dropback | 8.20% | 8.25% | — |
| Yards per designed run | 4.18 | 4.17 | — |
| Points per club-game | 20.30 | 20.05 | — |

The third-safety share rose from 12.68% to 29.72% in the matched cohort and from 12.38% to 29.75% in the held-out cohort. The third-corner share fell from 80.37% to 65.25% and from 79.80% to 64.09%. Both moved toward the NFL rank shares. The game still uses the three-safety package more frequently than the NFL lineup sample against both offensive groups. Overall sacks per dropback rose by 0.05 percentage points and points fell by 0.25 per club-game.

All 46 focused tests passed on `cd55c928`, including both unchanged tackle and unblocked pressure suites. The Mac release queue still runs its full checks before publication. [Focused hosted job](https://github.com/MPags02/sunday-personnel/actions/runs/47595898786/job/145912704979)
