# Sack rates through six seasons on released #474

The sack rate on released d4230fb2 fell from 8.06% in season one to 6.22% in season six, a 23% relative decline. It fell in all eight careers. About half of the paired decline occurred by season two. Passing opportunities per club-game increased from 33.96 to 34.89. Applying the observed rates to that larger volume would add about 0.067 sacks per club-game, while the lower rate at comparable volume accounts for a loss of 0.632. The net decline is 0.565 sacks per club-game. [Released career replay](https://github.com/MPags02/sunday-personnel/actions/runs/47919113283)

The earlier #420 snapshot fell from 7.84% to 6.27% on the same seeds. The current release shows a similar endpoint with a steeper decline. Several engine changes separate the snapshots, so the comparison describes the current scale of the issue. [Earlier passing-situation study](https://github.com/MPags02/sunday-personnel/blob/672a305463350a12328f294c3ffcbc444f90f233/Tools/Experiments/SacksAcrossSeasons/released-passing-situations-results.md)

Before season two, the filmed passer sample gained 3.66 awareness and 1.11 speed points. Tracked blocker and front-rusher technique also increased. Those averages combine development, roster changes and play selection. The size of the first-year drop favors checking post-threat decisions on matched season-one and season-two fixtures. The older recognition review lowered opening-season sacks by more than it raised late-career sacks. [Earlier recognition review](https://github.com/MPags02/sunday-personnel/blob/c6cc5680e6f3ab6a47d84153f74e4d00b6f2c5dc/Tools/Experiments/SacksAcrossSeasons/coverage-relative-recognition-results.md)

| Career season | Pass attempts | Sacks | Sack rate | Pass opportunities per club-game | Sacks per club-game | Charted samples per club-game |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 135,871 | 11,906 | 8.06% | 33.956 | 2.736 | 35.908 |
| 2 | 136,800 | 10,473 | 7.11% | 33.840 | 2.406 | 35.791 |
| 3 | 138,995 | 10,126 | 6.79% | 34.265 | 2.327 | 36.161 |
| 4 | 139,359 | 10,036 | 6.72% | 34.328 | 2.306 | 36.170 |
| 5 | 140,918 | 10,043 | 6.65% | 34.688 | 2.308 | 36.422 |
| 6 | 142,378 | 9,449 | 6.22% | 34.887 | 2.171 | 36.553 |

| Season 6 minus season 1 | Paired effect [95% interval] |
| --- | ---: |
| Sack rate (percentage points) | -1.841 [-2.545, -1.138] |
| Sacks per club-game | -0.565 [-0.812, -0.318] |
| Pass-opportunity volume contribution | +0.067 [+0.029, +0.101] |
| Sacks per opportunity contribution | -0.632 [-0.873, -0.391] |

Sack rate fell in 8 of 8 careers.
Season 2 minus season 1 was -0.951 [-1.184, -0.734] percentage points.

| Charted skill sample | Season 1 | Season 2 | Season 6 |
| --- | ---: | ---: | ---: |
| Passer awareness | 73.29 | 76.95 | 80.18 |
| Passer speed | 71.94 | 73.05 | 68.13 |
| Offensive line technique | 72.69 | 74.00 | 76.15 |
| Tracked EDGE technique | 70.30 | 71.68 | 74.01 |
| Tracked DT technique | 70.39 | 71.39 | 73.13 |

The source covers 48 regular seasons and 13,056 games. Official sack rate uses attempts plus sacks. The charted column counts plays with pass evidence and includes scrambles where charted. Paired intervals resample the eight careers 10,000 times. The volume and rate contributions use each pair’s average rate and volume, respectively. Tracked pass-rusher skill samples cover rushers named by the recorded protection assignments.

For reproduction, unpack `career-trends-released-474-first-four` and `career-trends-released-474-second-four` from the linked run into one folder. Both cohorts matched the SHA-256 sums used in the existing exact-career checks.

```sh
python3 -B Tools/Experiments/SacksAcrossSeasons/released-474-sacks.py /path/to/artifacts
```
