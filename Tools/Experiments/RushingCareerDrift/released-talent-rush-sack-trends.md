# Rushing and sack trends after the released talent changes

The same eight seeds ran for six seasons on released `4064ddf8` and on `741e2700` with Claude’s seasonal longevity change. Each arm completed 13,056 regular-season games. Both arms use the same starting schedules, simulation steps, draft selection policy and observer. The preview changes how individual player careers age, so the teams and games can diverge as the seasons run. [Hosted replay and result summaries](https://github.com/MPags02/sunday-personnel/actions/runs/47632275852)

## Released career trajectory

| Season | Designed yards per run | Ordinary yards per handoff | Sacks | Official attempts | Sack rate | Charted pass plays |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 4.124 | 4.078 | 12379 | 144840 | 7.87% | 164420 |
| 2 | 4.097 | 4.037 | 11035 | 146157 | 7.02% | 164104 |
| 3 | 4.071 | 4.014 | 10273 | 146633 | 6.55% | 163651 |
| 4 | 4.001 | 3.947 | 10021 | 148015 | 6.34% | 164326 |
| 5 | 3.961 | 3.909 | 9506 | 148695 | 6.01% | 164088 |
| 6 | 3.878 | 3.832 | 9686 | 150029 | 6.06% | 165228 |

Sack rate uses sacks divided by official attempts plus sacks. Charted pass plays include other pass outcomes, so they serve only as the sample for exposure-weighted skills. The released sack rate fell in all eight careers and declined by 23% in the pooled sample. Ordinary handoffs lost 0.246 yards per carry. The earlier `342afff9` run lost 0.249 yards per ordinary handoff on the same seeds. [Earlier matched rushing report](https://github.com/MPags02/sunday-personnel/blob/08481fed1c4755557e3032dee1b651f4e3531aa0/Tools/Experiments/RushingCareerDrift/released-rush-drift.md)

## Seasonal longevity comparison

| Metric | Released season 1 | Released season 6 | Longevity season 1 | Longevity season 6 |
| --- | ---: | ---: | ---: | ---: |
| Designed rushing yards per carry | 4.124 | 3.878 | 4.145 | 3.850 |
| Ordinary handoff yards per carry | 4.078 | 3.832 | 4.098 | 3.783 |
| Sack rate in percentage points | 7.87 | 6.06 | 7.86 | 5.82 |
| Carrying RB speed | 71.692 | 65.018 | 71.583 | 65.354 |
| Run-blocking OL power | 72.715 | 71.098 | 72.709 | 71.115 |
| Run-defense LB awareness | 69.910 | 75.520 | 69.946 | 76.392 |
| Passer technique | 74.117 | 79.908 | 73.953 | 80.030 |
| Pass-protection OT technique | 71.465 | 75.999 | 71.450 | 76.750 |
| Tracked EDGE technique | 70.315 | 74.060 | 70.226 | 73.298 |

For each seed, the paired comparison subtracts the released season 6 minus season 1 change from the corresponding longevity change. The table averages those eight differences equally and gives a percentile interval from 10,000 paired seed resamples.

| Metric | Mean paired difference | 95% interval | Seeds with a lower change on the preview |
| --- | ---: | ---: | ---: |
| Designed rushing yards per carry | -0.049 | -0.192 to 0.096 | 5 of 8 |
| Ordinary handoff yards per carry | -0.067 | -0.216 to 0.082 | 5 of 8 |
| Sack rate in percentage points | -0.237 | -0.800 to 0.338 | 4 of 8 |

The preview leaves the rushing decline in place. Carrying-back speed still falls by more than six points, run-defense linebacker awareness still improves, and both block and run outcomes change with personnel. The earlier matched fixture intervention recovered 0.136 yards per run by restoring back speed alone. That result supports keeping back speed in the next rushing diagnosis. [Matched trait intervention](https://github.com/MPags02/sunday-personnel/blob/08481fed1c4755557e3032dee1b651f4e3531aa0/Tools/Experiments/RushingCareerDrift/released-rush-drift.md)

For sacks, the released passer and tackle technique samples rose faster than tracked edge technique. The longevity arm retains the sack decline. These exposures are descriptive because rosters, assignments and game states change together. Both #381 and #323 remain open.
