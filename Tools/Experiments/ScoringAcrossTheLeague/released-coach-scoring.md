# League scoring after the head-coach release

Published 26b041c2 and d4bd4074 cover eight matched careers, 48 regular seasons and 13,056 games per release. Each season contributes 544 club-games. The revisions include other intervening changes as well as the head-coach release. Intervals resample the eight matched careers 20,000 times.

| Career seasons | Before points per club-game | After points per club-game | Paired change [95% interval] |
| --- | ---: | ---: | ---: |
| 1 | 18.992 | 18.832 | -0.160 [-0.519, +0.177] |
| 2 | 19.547 | 19.461 | -0.086 [-0.602, +0.402] |
| 3 | 19.531 | 19.837 | +0.306 [+0.011, +0.662] |
| 4 | 19.749 | 19.540 | -0.209 [-0.809, +0.349] |
| 5 | 19.316 | 19.136 | -0.180 [-1.038, +0.759] |
| 6 | 18.679 | 18.950 | +0.272 [-0.450, +1.056] |
| All six | 19.302 | 19.293 | -0.009 [-0.342, +0.315] |

Season six minus season one was -0.314 before and +0.119 after. The paired change in that trend was +0.432 [-0.082, +1.034] points per club-game.

The retained data contains league scoring totals. Club-by-club scoring tails and the possession diagnostics require the separate #123 game records. The issue's reference range for the 2022–2025 NFL seasons is 21.77 to 23.01 points per club-game.

Reproduced from [the pre-coach cohort](https://github.com/MPags02/sunday-personnel/actions/runs/47979909257) and [the coach-release cohort](https://github.com/MPags02/sunday-personnel/actions/runs/48110218533). Download the four artifact ZIPs by their pinned numeric IDs as `<id>.zip` and pass the containing directory to `released-coach-scoring.py`.
