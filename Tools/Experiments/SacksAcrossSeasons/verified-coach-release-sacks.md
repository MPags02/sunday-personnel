# Sack rates after the coach release

The five [workflow archives](https://github.com/MPags02/sunday-personnel/actions/runs/48110218533) matched their pinned SHA-256 digests. Rerunning the exact reducer reproduced the hosted table byte for byte. An independent calculation matched all 48 seed-season pairs and their official sack rates. The first coach-release career also matched its deterministic hosted repeat.

The pre-coach engine matches published 26b041c2. The coach arm uses published d4bd4074. Both arms have eight matching career seeds and 13,056 games. Sack rate uses official sacks divided by pass attempts plus sacks. Intervals resample careers.

| Season | Before attempts | After attempts | Before sacks | After sacks | Before sack rate | After sack rate | Paired rate change, pp [95% interval] |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 138,994 | 137,065 | 12,234 | 12,118 | 8.092% | 8.120% | +0.028 [-0.262, +0.314] |
| 2 | 140,056 | 137,415 | 10,790 | 10,496 | 7.148% | 7.093% | -0.055 [-0.315, +0.245] |
| 3 | 141,975 | 139,907 | 9,769 | 9,818 | 6.437% | 6.553% | +0.116 [-0.262, +0.448] |
| 4 | 143,690 | 139,157 | 10,119 | 9,760 | 6.578% | 6.550% | -0.028 [-0.303, +0.214] |
| 5 | 143,825 | 141,796 | 9,964 | 9,714 | 6.469% | 6.408% | -0.062 [-0.705, +0.457] |
| 6 | 145,647 | 140,971 | 9,772 | 10,026 | 6.278% | 6.641% | +0.363 [-0.213, +0.921] |

| Time window | Before, pp | After, pp | Change in the trend, pp [95% interval] |
| --- | ---: | ---: | ---: |
| Seasons 1–2 | -0.944 | -1.027 | -0.083 [-0.489, +0.272] |
| Seasons 1–6 | -1.813 | -1.479 | +0.335 [-0.141, +0.786] |

| Sack count change per club-game | Pass volume [95% interval] | Sack rate [95% interval] |
| --- | ---: | ---: |
| After release minus before, season one | -0.037 [-0.054, -0.021] | +0.011 [-0.089, +0.110] |
| After release minus before, season six | -0.065 [-0.083, -0.046] | +0.124 [-0.080, +0.319] |
| After release, season six minus season one | +0.031 [+0.007, +0.056] | -0.512 [-0.701, -0.315] |
