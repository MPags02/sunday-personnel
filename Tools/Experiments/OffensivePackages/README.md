# Expanded offensive personnel

The release control `b665a471` and expanded review `165e95d1` each played 816 matched games and 816 held-out games. Each seed used the same 32 starting rosters and 272 fixed fixtures in both arms. The held-out seeds were separate from the initial choice of personnel rates. The replays reconcile eleven unique offensive players per live scrimmage snap and exclude tries, kneels, spikes and plays erased by accepted penalties. [Released control](https://github.com/MPags02/sunday-personnel/actions/runs/47501469413) · [Expanded review and 50 focused tests](https://github.com/MPags02/sunday-personnel/actions/runs/47500916583).

| Metric | Matched released | Matched expanded | Held-out released | Held-out expanded |
| --- | ---: | ---: | ---: | ---: |
| 11 personnel | 70.24% | 56.76% | 69.08% | 55.72% |
| 12 personnel | 29.76% | 23.28% | 30.92% | 24.37% |
| 21 personnel | 0.00% | 7.63% | 0.00% | 7.78% |
| 22 personnel | 0.00% | 2.52% | 0.00% | 2.49% |
| 13 personnel | 0.00% | 3.23% | 0.00% | 3.16% |
| 10 personnel | 0.00% | 1.53% | 0.00% | 1.57% |
| Six linemen | 0.00% | 5.05% | 0.00% | 4.91% |
| Empty backfield | 0.00% | 7.04% | 0.00% | 6.95% |
| Third RB share | 3.65% | 7.89% | 4.00% | 9.41% |
| Sixth OL share | 9.32% | 12.13% | 9.46% | 11.64% |
| Points per team-game | 23.44 | 22.96 | 22.64 | 21.92 |
| Rush yards per carry | 4.26 | 4.29 | 4.22 | 4.21 |
| Sacks per 100 dropbacks | 6.24 | 6.38 | 6.37 | 6.43 |
| Lead-back run blocks | 0 | 4,207 | 0 | 4,188 |
| Sixth-lineman run blocks | 0 | 2,154 | 0 | 2,192 |

Third back and sixth lineman are ranked by their total snaps for each club within a seed. The fixtures reset rosters between games, so this measures package usage and in-game replacements. It does not reproduce season-long depletion. The two-back and jumbo assertions use the saved jobs, verify the extra player's roster position, and reject a sixth lineman listed as a pass target or read.

The issue's 2023 table is one comparator. An independently filtered FTN Data via nflverse sample contains 33,508 regular-season runs and passes with an identified offense of eleven players and one quarterback. It includes 21,288 snaps in 11, 6,569 in 12, 2,448 in 21, 1,120 in 13, 463 in 22, 193 in 10, and 851 with at least six offensive linemen. The formation field gives shotgun, pistol and under center, so the 7% empty comparator comes from the issue. The issue includes different sample filters, and the figures should be read with their denominators. [FTN participation documentation](https://nflreadr.nflverse.com/reference/load_participation.html) · [Issue #420](https://github.com/MPags02/sunday-personnel/issues/420).

The candidate increased third-back and sixth-lineman usage in both samples. Mean scoring fell 0.49 and 0.72 points per club-game. The held-out sack rate increased 0.06 sacks per 100 dropbacks. Rushing yards per carry changed by +0.03 and -0.01. The full pressure-reference suites use their released tables. The rotation and big-nickel integration also has its own [projected-queue run](https://github.com/MPags02/sunday-personnel/actions/runs/47501406109).
