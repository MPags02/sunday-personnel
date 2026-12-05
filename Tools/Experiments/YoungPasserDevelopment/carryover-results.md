# Passer spread and year-to-year carryover

The historical engine had a 5.84-point completion-rate standard deviation versus 3.61 in the 2021–24 NFL sample. Its adjacent-season ANY/A correlation was 0.542 versus 0.373 in 2001–24 NFL results. The #251 and #331 talent previews reduced the completion spread and retained the high carryover, particularly for quarterbacks staying with one club.

The three engines reused six schedules over nine played seasons from the [young-passer study](https://github.com/MPags02/sunday-personnel/actions/runs/47515156175). Dispersion omits each career's opening season, giving 48 league seasons per revision. A passer needs 200 regular-season attempts to qualify. Rates and passer rating are calculated from season totals. NFL statistics come from the [nflverse player statistics release](https://github.com/nflverse/nflverse-data/releases/tag/stats_player).

| Source | Qualified passer seasons | Completion % SD | Sack % SD | ANY/A SD | Rating SD | 100+ ratings per league-season |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Historical public `6f214b46` | 1729 | 5.84 | 2.33 | 1.38 | 12.72 | 14.77 |
| #251 preview | 1661 | 5.51 | 2.58 | 1.25 | 11.67 | 8.96 |
| #251 + #331 preview | 1674 | 5.58 | 2.71 | 1.27 | 12.05 | 8.46 |
| NFL 2021–24 | 140 | 3.61 | 2.21 | 1.12 | 10.20 | 7.75 |

| Source | All adjacent pairs | Same club | Changed club |
| --- | ---: | ---: | ---: |
| Historical public `6f214b46` | 0.542 (1213) | 0.600 (987) | 0.265 (225) |
| #251 preview | 0.561 (1219) | 0.594 (1045) | 0.293 (168) |
| #251 + #331 preview | 0.590 (1215) | 0.648 (1044) | 0.182 (168) |
| NFL 2001–24 | 0.373 (563) | 0.403 (496) | -0.021 (67) |
| NFL 2011–24 | 0.350 (337) | 0.391 (293) | -0.090 (44) |

Each cell in the second table shows the Pearson correlation and pair count. Both seasons must qualify and be consecutive. The pooled count includes quarterback seasons with multiple clubs. Engine club splits come from team statistics. The NFL season aggregate supplies the listed club, so cross-club comparisons are approximate. Treat the smaller changed-club estimates as descriptive.

## Current public engine and the #356 quarterback review

The [completed current replay](https://github.com/MPags02/sunday-personnel/actions/runs/47521024895) compared public `0204941e`, which includes the released injury work, against that exact source plus the queued quarterback review at `85baec45`. Each arm finished six matched nine-season careers, covering 14,688 regular-season games. The table applies the same 200-attempt rule and spread window as the historical comparison.

| Source | Qualified passer seasons | Completion % SD | ANY/A SD | Rating SD | All adjacent ANY/A pairs | Same club pairs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Public `0204941e` | 1735 | 5.90 | 1.347 | 12.45 | 0.566 (1222) | 0.624 (985) |
| Public + #356 | 1757 | 5.66 | 1.370 | 12.55 | 0.576 (1243) | 0.616 (1026) |

#356 narrowed completion-rate standard deviation by 0.24 points. Resampling the same six career seeds together 2,000 times gave a 95% interval of -0.404 to -0.084 points. The observed change in year-to-year ANY/A correlation was +0.010, with an interval of -0.050 to +0.067. For stayers, the change was -0.008, with an interval of -0.065 to +0.053.

The two arms had 1,008 of the same qualified passer-seasons in the spread window. In that set, completion-rate spread fell from 5.52 to 5.25. Among 746 identical qualifying pairs, carryover went from 0.572 to 0.546. The spread result survives matching players. The carryover conclusion depends on which passers qualified, and both estimates remain above the historical NFL comparison.

Claude's #325 situational pass mix at `d40c42b6` conflicts with both current public source and the #356 projection in `FootballGame.swift` and `CatchPointCreditTests.swift`. Re-measure after its integration. The replay supports keeping #389 open without an additional gameplay change.
