# Rushing drift after the run-contact release

Designed rushing declined from 4.199 to 3.937 yards per carry after #380, with declines in seven of eight careers. Before the release it fell from 4.194 to 3.864, with declines in all eight. The mean paired change in the decline was +0.070 yards per carry (95% seed-resampled interval -0.036 to +0.187). The release changes contact outcomes and leaves a substantial late-career rushing decline. [#381](https://github.com/MPags02/sunday-personnel/issues/381)

The comparison uses the adjacent public trees `41a3b403` and `96003dbe`. Their only production differences are FootballGame and RunRead. The eight seeds have identical opening roster skill summaries across arms. Each arm contains 48 completed seasons and 13,056 regular-season games, with the same calendar and user draft procedure. The first baseline career repeated all six reports byte for byte. The four artifacts reconcile all 96 season reports, every designed-run subtype and each contact group to the original yards, counts and carry tails. [Observer](https://github.com/MPags02/sunday-personnel/commit/ecf61398694fa0672433260a49252739c7b70004) · [Hosted runs and data](https://github.com/MPags02/sunday-personnel/actions/runs/47700471769)

## Carry outcomes by season

These are pooled designed-run rates. Scrambles and kneels are excluded. A stuffed carry gains zero yards or less. Arrows show the before-release and released result for the same career season.

| Season | Designed YPC before | Designed YPC released | Ordinary handoff YPC before | Ordinary handoff YPC released | Stuffed | 10+ yards | 20+ yards |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 4.194 | 4.199 | 4.147 | 4.142 | 19.11% → 21.13% | 10.60% → 10.82% | 2.05% → 2.72% |
| 2 | 4.113 | 4.160 | 4.052 | 4.083 | 19.50% → 21.18% | 10.30% → 10.57% | 1.99% → 2.57% |
| 3 | 4.128 | 4.103 | 4.060 | 4.051 | 19.44% → 21.43% | 10.23% → 10.44% | 2.00% → 2.53% |
| 4 | 4.045 | 4.065 | 4.006 | 4.000 | 19.85% → 21.41% | 9.96% → 10.16% | 1.94% → 2.45% |
| 5 | 3.988 | 4.027 | 3.921 | 3.974 | 20.30% → 21.92% | 9.86% → 10.12% | 1.85% → 2.43% |
| 6 | 3.864 | 3.937 | 3.815 | 3.892 | 20.99% → 22.14% | 9.49% → 9.81% | 1.76% → 2.32% |

The arms contain 690,575 and 686,580 designed carries, respectively. Carry volume in the release arm moved from 26.39 to 26.21 per club-game. The release arm had more stuffed runs and more 20-yard runs in every season. The paired change in the ordinary handoff decline was +0.084 yards per carry (95% interval -0.024 to +0.198).

| Seed | Before season 1 | Before season 6 | Released season 1 | Released season 6 | Paired change in decline |
| --- | ---: | ---: | ---: | ---: | ---: |
| 381021 | 4.262 | 3.658 | 4.165 | 3.729 | +0.169 |
| 381047 | 4.226 | 3.935 | 4.307 | 4.045 | +0.030 |
| 381073 | 4.052 | 3.730 | 3.911 | 3.932 | +0.344 |
| 381091 | 4.296 | 4.035 | 4.454 | 4.161 | -0.031 |
| 381107 | 4.378 | 3.689 | 4.375 | 3.956 | +0.269 |
| 381131 | 4.247 | 4.147 | 4.146 | 3.933 | -0.112 |
| 381163 | 4.189 | 4.008 | 4.261 | 3.964 | -0.115 |
| 381191 | 3.887 | 3.687 | 3.965 | 3.770 | +0.005 |

The paired comparison takes the change from season 1 to season 6 for each arm within the same seed. It subtracts the baseline change from the released change and averages the eight pairs equally. The intervals use 10,000 paired resamples of the eight seeds. Results can diverge within a career as games and rosters change.

## First-contact accounting

Each group’s contribution is its yards divided by all designed carries in that arm and season. The change in these contributions sums to the change in pooled YPC. The uncharted group has no first-contact outcome in the event record.

| First-contact outcome | Before share, season 1 → 6 | Released share, season 1 → 6 | Before change in YPC contribution | Released change in YPC contribution |
| --- | ---: | ---: | ---: | ---: |
| Held | 77.14% → 78.57% | 77.43% → 78.46% | -0.097 | -0.053 |
| Escaped | 15.66% → 14.93% | 15.47% → 15.11% | -0.102 | -0.092 |
| Uncharted | 7.20% → 6.51% | 7.10% → 6.43% | -0.132 | -0.118 |

Held contact accounts for about 0.044 yards per carry of the 0.069 difference in the pooled declines. Uncharted carries account for 0.118 yards per carry of the remaining decline. Their share also falls, so the decline spans multiple recorded outcomes.

In the released arm first-contact distance was recorded for 84.61% of designed runs in season 1 and 86.06% in season 6. Within that subset, mean yards before contact fell from 1.051 to 1.004, and mean yards after contact fell from 2.659 to 2.526. Contact was at or behind the line on 36.83% and 37.56% of the distance-charted runs. The comparable baseline shares were 41.20% and 42.59%.

## Skill movement on the released engine

| Skill among sampled run participants | Season 1 | Season 6 | Change |
| --- | ---: | ---: | ---: |
| Carrying RB speed | 71.48 | 65.83 | -5.65 |
| Blocking offensive line power | 73.10 | 71.29 | -1.81 |
| Run-defense linebacker awareness | 68.99 | 75.23 | +6.24 |
| Run-defense defensive tackle technique | 69.69 | 73.19 | +3.51 |

Across the opening and closing roster snapshots, running backs present at both endpoints in the same position lost 0.66 speed points per player-season on average. The under-25 group gained 0.13 (1,816 player-seasons), ages 25–29 lost 0.70 (2,735), and ages 30 and older lost 2.42 (736). The sampled retained backs averaged gains of 0.50 to 0.54 at each offseason transition. Season-six active backs from later drafts averaged 62.49 speed, compared with 59.65 among remaining opening-roster backs. The age bands use age at the first snapshot of each player-season.

The earlier same-fixture study restored run outcomes most strongly by returning back speed to its earlier level. This career study continues to show an age-related speed loss among active backs alongside improvements in the sampled front defenders. The paired career comparison isolates the released code change at the start. Its later outcomes reflect the resulting rosters and games, while the skill observations describe which players took the snaps. #381 remains open. [Earlier matched trait study](https://github.com/MPags02/sunday-personnel/blob/08481fed1c4755557e3032dee1b651f4e3531aa0/Tools/Experiments/RushingCareerDrift/released-rush-drift.md)
