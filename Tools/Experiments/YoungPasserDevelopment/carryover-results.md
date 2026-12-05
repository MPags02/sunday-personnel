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

The [current hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47521024895) compares public `0204941e`, which includes the published injury work, with that exact base plus Claude's queued #356 review at `85baec45`. Claude's #325 situational pass mix conflicts with the active refit in the game call path and two fixtures. Its follow-up measurement depends on that integration.
