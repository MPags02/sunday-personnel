# League scoring across the published rush update

Published 7b2b0ee4 and 88a531fe cover eight matched careers, 48 regular seasons and 13,056 games per release. Each season contributes 544 club-games. The release includes pass timing, rush, protection and clock changes. Intervals resample the eight matched careers 20,000 times.

| Career seasons | Before points per club-game | After points per club-game | Paired change [95% interval] |
| --- | ---: | ---: | ---: |
| 1 | 18.832 | 20.412 | +1.580 [+1.084, +2.079] |
| 2 | 19.461 | 21.215 | +1.754 [+1.569, +1.964] |
| 3 | 19.837 | 21.774 | +1.937 [+1.394, +2.488] |
| 4 | 19.540 | 21.543 | +2.003 [+0.958, +2.937] |
| 5 | 19.136 | 21.895 | +2.758 [+2.037, +3.489] |
| 6 | 18.950 | 21.517 | +2.566 [+1.841, +3.354] |
| All six | 19.293 | 21.393 | +2.100 [+1.625, +2.598] |

Season six minus season one was +0.119 before and +1.104 after. The paired change in that trend was +0.986 [+0.335, +1.580] points per club-game.

The retained data contains league scoring totals. Club-by-club scoring tails and the possession diagnostics require the separate #123 game records. The issue's reference range for the 2022–2025 NFL seasons is 21.77 to 23.01 points per club-game.

Reproduced from [the paired rush-release replays](https://github.com/MPags02/sunday-personnel/actions/runs/48251401011). Download the four archive ZIPs by their pinned artifact IDs as `<id>.zip` and pass the containing directory to `released-rush-scoring.py`. The separate 48-calendar opening-season study checks individual club scores and possessions.
