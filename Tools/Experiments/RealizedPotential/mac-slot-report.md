# Scouting potential on the current Mac release projection

The exact #425 queue projection `41bb690c` includes the kicker roster change and the projected predecessors through #421. It uses the existing forecast coefficients. The replay ran three eight-season careers using evaluation seeds 42517, 42519 and 42523. It compares the existing upside range and the calibrated projection on the same players and outcomes. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47595898900)

Each row below pools 1,008 preseason rookie reads for players observed on a roster at age 27 or later. Peak means their highest subsequently observed rostered overall within the eight-year horizon. The same age and coverage filters apply to both reads. This sample has limited reach into late-career outcomes and leaves out players who did not make the observed age cutoff. [Original training and evaluation protocol](https://github.com/MPags02/sunday-personnel/blob/0152026a5032a36ea3aee6486f79c2ddbaf50180/Tools/Experiments/RealizedPotential/README.md)

| Measure | Owning club before | Owning club with #425 | Other club before | Other club with #425 |
| --- | ---: | ---: | ---: | ---: |
| Peak in range | 55.85% | 76.19% | 55.36% | 59.72% |
| Peak below range | 42.76% | 10.62% | 34.13% | 18.75% |
| Peak above range | 1.39% | 13.19% | 10.52% | 21.53% |
| Mean midpoint absolute error | 2.95 | 1.72 | 4.02 | 3.34 |
| Average width | 5.12 | 3.85 | 7.11 | 6.18 |

| Seed | Rookie reads | Owning-club peak in range | Owning-club midpoint error |
| --- | ---: | ---: | ---: |
| 42517 | 349 | 49.86% → 75.07% | 3.03 → 1.79 |
| 42519 | 323 | 61.30% → 75.54% | 2.91 → 1.71 |
| 42523 | 336 | 56.85% → 77.98% | 2.91 → 1.66 |

The owning-club interval improved coverage and midpoint error in all three careers. For other clubs, coverage was even on one seed and improved in the two others, while the mean error fell on all three. Both observer groups had more peaks above the upper bound after calibration. All 21 focused potential and scouting cases passed on the same tree. [Core checks](https://github.com/MPags02/sunday-personnel/actions/runs/47595898900/job/145912705224)

The native iPhone check passed on the same production tree. It opened an existing career, verified the potential field in a rostered player’s file, and checked the corresponding field on a college scouting report. [iPhone result](https://github.com/MPags02/sunday-personnel/actions/runs/47596026125/job/145913079458)
