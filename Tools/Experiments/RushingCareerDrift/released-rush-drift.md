# Six-season rushing trend after the run-front release

The replay covers eight fixed league seeds on the released `342afff9` tree, after #247 and #111 changed how the run front supplies the initial lane. The existing observer charts each regular-season game and excludes kneels and scrambles from designed runs. The eight careers supply 48 league seasons and 13,056 games. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47596473630)

| Career season | Designed yards per carry | Ordinary handoff yards per carry | Stuffed | Ten yards or more | Twenty yards or more | Designed carries per club-game |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 4.125 | 4.070 | 19.65% | 10.19% | 2.14% | 25.64 |
| 2 | 4.084 | 4.024 | 19.59% | 10.14% | 1.91% | 25.57 |
| 3 | 4.043 | 3.998 | 20.01% | 10.00% | 1.99% | 25.69 |
| 4 | 3.993 | 3.931 | 20.17% | 9.86% | 1.86% | 25.56 |
| 5 | 3.978 | 3.913 | 20.15% | 9.78% | 1.87% | 25.69 |
| 6 | 3.871 | 3.821 | 21.09% | 9.49% | 1.74% | 25.50 |

Yards per designed carry fell in all eight careers. Individual year-six changes ranged from -0.362 to -0.052. Pooled ordinary handoffs declined by 0.249 yards per carry. That decline remains after the released front change. The previous unreleased lane patch remains held at its own pressure gate. [Earlier paired handoff study](https://github.com/MPags02/sunday-personnel/blob/68e4bcb5c1a24a261a12bdd829e80ae78168ec0c/Tools/Experiments/RushingCareerDrift/handoff-mechanism-report.md)

| Players on recorded designed runs | Mean speed, season 1 to 6 | Mean power, season 1 to 6 | Mean technique, season 1 to 6 | Mean awareness, season 1 to 6 |
| --- | ---: | ---: | ---: | ---: |
| Running backs carrying the ball | 71.55 → 65.75 | 70.41 → 68.71 | 72.02 → 74.18 | 71.30 → 75.63 |
| Offensive linemen | 55.95 → 53.23 | 72.88 → 70.96 | 73.23 → 76.41 | 71.93 → 76.09 |
| Linebackers | 70.25 → 65.01 | 70.55 → 66.80 | 70.23 → 73.45 | 70.12 → 76.02 |
| Defensive tackles | 54.08 → 50.68 | 70.01 → 70.21 | 70.03 → 73.77 | 69.42 → 74.87 |
| Edge defenders | 69.28 → 67.75 | 69.57 → 70.35 | 69.86 → 74.36 | 69.37 → 75.71 |

Ball-carrying backs lost 5.81 speed points over the period. Defensive ends and tackles gained power, technique and awareness while losing some speed. The linebacker group also lost speed and power. Linebacker awareness reached 77.61 on year-six runs for players who remained from the opening roster, and 74.11 for players drafted later. These are snap-weighted observations and can change when the lineup changes. Matched trait interventions can establish how much of the loss comes from back speed, blocking power or improvements in defensive technique and awareness.

## When those skills moved

Across the five transitions, the speed of the active running-back roster fell 6.16 points from opening to opening. Most of the decline occurred during the season. Speed changes among the same players contributed 3.24 points of that loss. Changes in roster composition accounted for the other 2.24 points of the in-season loss. The retention step recovered some temporary in-season speed loss, consistent with the code that reverses the seasonal preview before applying the permanent annual changes.

| Skill across the active roster | In-season change | Same-player contribution during the season | Full offseason change | Same-player contribution through the retention step | Total change from opening to opening |
| --- | ---: | ---: | ---: | ---: | ---: |
| Running back speed | −5.48 | −3.24 | −0.68 | +2.29 | −6.16 |
| Linebacker awareness | −0.62 | +1.03 | +4.88 | +3.78 | +4.26 |
| Defensive tackle technique | −0.32 | +1.34 | +3.95 | +2.43 | +3.63 |
| Edge defender technique | +1.04 | +1.18 | +2.58 | +2.04 | +3.62 |

Each same-player contribution sums rating changes for player IDs matched at the same position, divided by the destination roster size for that transition. The in-season remainder comes from changes in roster composition. The offseason remainder includes both roster changes and development after retention.

The released seasonal preview uses the position's default aging profile. Claude already has a #251 change that uses the player's own longevity in that preview. The next stage is the [paired trait study](https://github.com/MPags02/sunday-personnel/actions/runs/47598746587), which restores the measured shifts on copies of the same games and checks every unchanged control against the replay. [Existing longevity review](https://github.com/MPags02/sunday-personnel/commit/fdf40c229)

## Paired season-six fixtures

Every arm used the actual week, rosters, game seed and opponents from 2,176 season-six fixtures. The control exactly reproduced the original eight careers' season-six designed-run counts, yards, stuffs and long runs. For each separate arm, a copy of the roster receives that career's measured season-one to season-six skill shift in reverse. The original game alone advances the career. Totals for handoffs here include option gives. [Paired hosted results](https://github.com/MPags02/sunday-personnel/actions/runs/47598746587)

| Intervention | Designed yards per carry | Change from control | Handoff yards per carry | Stuffed designed runs | Careers with higher designed YPC |
| --- | ---: | ---: | ---: | ---: | ---: |
| Released control | 3.871 | 0.000 | 3.831 | 21.09% | — |
| Restore running-back speed | 4.006 | 0.136 | 3.970 | 20.56% | 8 of 8 |
| Restore linebacker awareness | 3.932 | 0.061 | 3.887 | 20.62% | 8 of 8 |
| Restore linebacker technique | 3.902 | 0.031 | 3.864 | 20.93% | 6 of 8 |
| Restore offensive-line power | 3.898 | 0.028 | 3.858 | 20.78% | 7 of 8 |
| Restore edge and tackle power, technique and awareness | 3.890 | 0.020 | 3.850 | 20.49% | 5 of 8 |
| Apply all five changes | 4.171 | 0.301 | 4.142 | 18.88% | 8 of 8 |

Running-back speed had the largest effect among the individual changes. Restoring it recovered 0.136 yards per designed carry, with gains from 0.043 to 0.235 in all eight careers. Linebacker awareness recovered 0.061, compared with 0.299 in the older study before the run-front changes. Changing the skills can also change lineup choices and play outcomes inside a game. That is part of the measured response, and the individual effects need not add up. This supports checking how the running-back speed loss occurs before choosing an engine adjustment. Claude's existing individual-longevity preview remains the relevant aging dependency.
