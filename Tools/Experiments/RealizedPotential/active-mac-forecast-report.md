# Scouting potential on the active Mac candidate

The Mac picked up `ec202e89` on `229363b4` while #421 was held. The three existing evaluation careers ran eight seasons each. Each pair of forecasts uses the same player, scouting date and eventual rostered peak. The sample includes 958 rookie forecasts for players who remained observable on a roster at age 27 or later. [Exact hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47604980402) · [Evaluation protocol](https://github.com/MPags02/sunday-personnel/blob/0152026a5032a36ea3aee6486f79c2ddbaf50180/Tools/Experiments/RealizedPotential/README.md)

| Measure | Owning club before | Owning club with #425 | Other club before | Other club with #425 |
| --- | ---: | ---: | ---: | ---: |
| Peak inside the range | 54.91% | 76.51% | 57.20% | 59.39% |
| Peak below the range | 43.84% | 9.39% | 32.57% | 18.79% |
| Peak above the range | 1.25% | 14.09% | 10.23% | 21.82% |
| Mean absolute midpoint error | 2.98 | 1.76 | 3.96 | 3.39 |
| Mean range width | 5.17 | 3.89 | 7.22 | 6.18 |

| Seed | Rookie forecasts | Owning-club coverage | Other-club coverage |
| --- | ---: | ---: | ---: |
| 42517 | 351 | 47.58% → 77.49% | 55.56% → 60.68% |
| 42519 | 305 | 58.69% → 76.72% | 57.70% → 58.69% |
| 42523 | 302 | 59.60% → 75.17% | 58.61% → 58.61% |

All three careers improved owning-club coverage and reduced midpoint error for both observers. Other-club coverage rose in two careers and held in one. The narrower ranges also put more eventual peaks above the forecast for both observers. All 21 focused scouting, development and draft cases passed on the active revision. The Mac still controls the release decision. [Focused checks](https://github.com/MPags02/sunday-personnel/actions/runs/47604980402/job/145941433970)
