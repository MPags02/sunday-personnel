# First fitted tackle travel across eight careers

The released control is d4bd4074 and the trial is a3cc2792. The adjustment halves how far a running back's power is from 70 for travel during the first fitted tackle. The direct escape calculation and later pursuit use their released inputs. All 31 focused tests passed, including both unchanged pressure suites.

All four [released](https://github.com/MPags02/sunday-personnel/actions/runs/48110218533) and [trial](https://github.com/MPags02/sunday-personnel/actions/runs/48112303004) archives matched their published SHA-256. Each arm contains 48 paired regular seasons and 13,056 games. The first career reproduced its deterministic repeat on each arm. The existing career reducer verifies matching opening rosters, game and carry totals. An independent calculation reproduces the designed-run averages, corrected club spread, scoring, long gains and their career changes. The 95% intervals resample whole careers.

| Season | Metric | Released | Trial | Paired change [95% interval] |
| ---: | --- | ---: | ---: | ---: |
| 1 | Club rushing spread | 0.654 | 0.598 | -0.055 [-0.097, -0.003] |
| 1 | Bottom-quartile YPC | 2.920 | 3.004 | +0.085 [-0.009, +0.176] |
| 1 | Designed-run YPC | 3.990 | 3.999 | +0.010 [-0.058, +0.065] |
| 1 | Running-back YPC | 3.878 | 3.872 | -0.006 [-0.066, +0.050] |
| 1 | 20+ gains per 100 carries | 2.660 | 2.684 | +0.024 [-0.099, +0.157] |
| 1 | Fumbles per 100 carries | 1.606 | 1.549 | -0.057 [-0.205, +0.114] |
| 1 | Escapes per 100 charted carries | 17.721 | 17.574 | -0.147 [-0.658, +0.349] |
| 6 | Club rushing spread | 0.485 | 0.416 | -0.069 [-0.141, +0.012] |
| 6 | Bottom-quartile YPC | 2.911 | 2.867 | -0.044 [-0.153, +0.066] |
| 6 | Designed-run YPC | 3.737 | 3.617 | -0.120 [-0.233, +0.000] |
| 6 | Running-back YPC | 3.637 | 3.517 | -0.119 [-0.235, -0.000] |
| 6 | 20+ gains per 100 carries | 2.380 | 2.215 | -0.165 [-0.303, -0.018] |
| 6 | Fumbles per 100 carries | 1.643 | 1.576 | -0.067 [-0.192, +0.056] |
| 6 | Escapes per 100 charted carries | 17.213 | 16.335 | -0.878 [-1.347, -0.454] |

| Season | Released points per club-game | Trial | Paired change [95% interval] |
| ---: | ---: | ---: | ---: |
| 1 | 18.832 | 18.846 | +0.014 [-0.229, +0.211] |
| 2 | 19.461 | 19.273 | -0.188 [-0.552, +0.218] |
| 3 | 19.837 | 19.172 | -0.665 [-1.109, -0.136] |
| 4 | 19.540 | 19.485 | -0.055 [-1.289, +0.724] |
| 5 | 19.136 | 19.270 | +0.133 [-0.747, +1.048] |
| 6 | 18.950 | 18.406 | -0.544 [-1.308, +0.192] |

| Season six minus season one | Released | Trial | Paired change [95% interval] |
| --- | ---: | ---: | ---: |
| Club rushing spread | -0.169 | -0.183 | -0.014 [-0.122, +0.089] |
| Bottom-quartile YPC | -0.009 | -0.138 | -0.129 [-0.299, +0.045] |
| Designed-run YPC | -0.253 | -0.382 | -0.130 [-0.243, -0.019] |
| Running-back YPC | -0.241 | -0.355 | -0.114 [-0.239, -0.001] |
| 20+ gains per 100 carries | -0.280 | -0.469 | -0.189 [-0.336, -0.040] |
| Fumbles per 100 carries | +0.038 | +0.027 | -0.010 [-0.161, +0.132] |
| Escapes per 100 charted carries | -0.507 | -1.239 | -0.731 [-1.311, -0.094] |
| Points per club-game | +0.119 | -0.440 | -0.558 [-1.371, +0.182] |

Hold the trial outside the release queue. The opening seasons narrowed the corrected club spread, but the trial deepened the six-season decline in designed-run efficiency and long gains. Recorded escapes also declined over time despite preserving the direct escape calculation. The result combines new on-field situations, lineups and personnel decisions across whole careers. The third-season scoring difference exceeds 0.5 points per club-game. These cohorts do not contain the individual lead-back ledgers needed to estimate a transfer slope.

| Arm | Cohort | Artifact | SHA-256 |
| --- | --- | ---: | --- |
| released-coach | first-four | 16189914765 | 534e8d8d7d22ce0311eb82aec57114ad44145b089b38ede1ace2352b33074863 |
| released-coach | second-four | 16191544520 | 8cff6ca8e16f9a2a17f6345eb4a70fd68ed0b30750ed8c95185ec0dd6c47f998 |
| first-wrap-travel | first-four | 16192917374 | f4d1e46fbc2f264bba71b8cb7dd99dc03295ca64543cfd69ae86ad0680c142e7 |
| first-wrap-travel | second-four | 16191274911 | e1b81c908787c48922a26ecb72f3d3d1b843da219dd986b39eba76317c5d7f76 |
