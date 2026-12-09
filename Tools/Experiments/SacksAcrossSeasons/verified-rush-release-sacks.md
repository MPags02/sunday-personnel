# Career sack rates across the published rush update

Eight paired career seeds ran on published revisions `7b2b0ee4` before the update and `88a531fe` after. The observer reconciles player pass attempts and sacks to every regular-season gamebook. Each release includes 48 seasons and 13,056 games. The paired estimates resample careers. Sack rate uses attempts plus sacks, matching the issue's NFL reference range of 6.6–7.0%.

| Season | Before attempts | After attempts | Before sacks | After sacks | Before sack rate | After sack rate | Paired rate change, pp [95% interval] |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 137,065 | 139,616 | 12,118 | 11,208 | 8.120% | 7.430% | -0.690 [-0.917, -0.483] |
| 2 | 137,415 | 141,999 | 10,496 | 9,954 | 7.093% | 6.548% | -0.545 [-0.859, -0.327] |
| 3 | 139,907 | 141,611 | 9,818 | 9,080 | 6.553% | 6.025% | -0.528 [-0.857, -0.212] |
| 4 | 139,157 | 143,289 | 9,760 | 9,236 | 6.550% | 6.046% | -0.504 [-0.851, -0.162] |
| 5 | 141,796 | 144,938 | 9,714 | 8,926 | 6.408% | 5.797% | -0.610 [-0.882, -0.332] |
| 6 | 140,971 | 147,502 | 10,026 | 8,977 | 6.641% | 5.732% | -0.909 [-1.313, -0.493] |

| Time window | Before, pp | After, pp | Change in the trend, pp [95% interval] |
| --- | ---: | ---: | ---: |
| Seasons 1–2 | -1.027 | -0.882 | +0.144 [-0.237, +0.510] |
| Seasons 1–6 | -1.479 | -1.698 | -0.220 [-0.759, +0.335] |

| Sack count change per club-game | Pass volume [95% interval] | Sack rate [95% interval] |
| --- | ---: | ---: |
| After release minus before, season one | +0.029 [+0.014, +0.042] | -0.238 [-0.318, -0.166] |
| After release minus before, season six | +0.079 [+0.055, +0.105] | -0.320 [-0.460, -0.174] |
| After release, season six minus season one | +0.087 [+0.056, +0.123] | -0.600 [-0.716, -0.483] |

## Remaining career decline

After the rush update, the first-to-sixth-season sack rate still fell in all eight careers.
The new season-six rate of 5.73% falls 0.87 percentage points below the bottom of the issue's
NFL range. The first transition declined in seven of eight careers. The paired intervals
for changes in both time windows include zero. The released update lowered the overall
rate at all six sampled ages, and the age-related decline remains.

As careers advanced on the updated engine, pass volume added an estimated 0.087 sacks per
club-game from age one to six, while the drop in sacks per opportunity took away 0.600.
The material gap follows the opportunity rate.

| Skill on charted passing snaps | Before year 1 | Before year 2 | Before year 6 | After year 1 | After year 2 | After year 6 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Quarterback awareness | 73.57 | 77.33 | 79.86 | 73.20 | 76.87 | 79.57 |
| Quarterback speed | 71.56 | 72.64 | 68.21 | 72.03 | 72.63 | 68.35 |
| Offensive line technique | 72.60 | 73.93 | 76.49 | 72.74 | 74.09 | 75.98 |
| Tracked edge technique | 70.54 | 71.67 | 73.40 | 70.92 | 71.69 | 73.60 |
| Tracked interior technique | 70.54 | 71.54 | 73.98 | 70.89 | 71.80 | 73.87 |

The skill rows are weighted by filmed assignments. Changing lineups, play selection and
route timing can all affect these samples. The earlier [matched awareness and speed replay](https://github.com/MPags02/sunday-personnel/blob/fda32068a2361210608ae38d61688af0c530851f/Tools/Experiments/SacksAcrossSeasons/early-pressure-results.md)
isolated those inputs on the older engine. The updated age-curve evidence leaves [#323](https://github.com/MPags02/sunday-personnel/issues/323) open.

The reducer reproduced the [hosted report](https://github.com/MPags02/sunday-personnel/actions/runs/48251401011)
byte for byte after verifying all five artifacts. Both pre-rush career ledgers also matched
the previously verified coach-release ledgers byte for byte. The hosted replay repeated the
first career independently on each engine.
