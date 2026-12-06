# Where the released six-season sack decline occurs

The replay used the eight original career seeds on public `dbee1d22`, which includes the expanded offensive packages. Each career played six regular seasons. Every game’s official attempts and sacks reconciled with its box score, for 13,056 games in total. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47637334243)

| Metric | Season 1 | Season 6 |
| --- | ---: | ---: |
| Official attempts | 140,733 | 145,287 |
| Official sacks | 11,970 | 9,721 |
| Sacks per official attempt plus sack | 7.84% | 6.27% |
| Charted pressure on official dropbacks with film | 29.54% | 27.02% |
| Sacks per charted pressure on official dropbacks | 26.64% | 23.30% |
| Mean release time on timed official throws | 1.999 s | 1.969 s |
| Scrambles | 7,341 | 6,480 |

The mix calculation separates shifts in the number of dropbacks in each group from changes in sack rate within a group. It averages the two seasons’ exposure weights and rates symmetrically. If only one season has a group, that season’s rate is used in both, assigning its contribution to mix. Results weight the eight career seeds equally. Intervals use 10,000 paired resamples of those seeds. Each grouping makes its own decomposition of the same total change.

| Grouping | Mix change | 95% interval | Within-group change | 95% interval |
| --- | ---: | ---: | ---: | ---: |
| Down, distance, formation and attack | +0.055 | -0.044 to +0.150 | -1.629 | -2.423 to -0.937 |
| Charted pressure | -0.633 | -1.064 to -0.289 | -0.940 | -1.389 to -0.579 |
| Passer and club | -1.159 | -1.772 to -0.587 | -0.414 | -0.711 to -0.180 |

Changes are percentage points. Passing situations common to both seasons covered more than 99.9% of dropbacks. The 1.57-point paired decline occurs within those situations, with little contribution from the mix of downs, distances, formations and attacks. The pressure grouping separates a 0.63-point decline from fewer pressures and a further 0.94-point decline from lower conversion within pressure groups. These are accounting components using the engine’s current pressure definition.

Passer/club combinations common to both seasons covered only about 27% of season-one and 32% of season-six exposure. The passer/club mix term depends on the missing-season assumption, so it is descriptive. The common pairs still show a decline within the same passer and club. Prior matched technique interventions likewise left most of the decline unexplained. [Technique replay](https://github.com/MPags02/sunday-personnel/blob/3f0dd1e31e0a6a3593fdca11da0ea97cc4e92e69/Tools/Experiments/SacksAcrossSeasons/season-six-technique-results.md)

#323 remains open. The results focus the remaining mechanism on how pressure becomes a sack and how pressure changes once the passing situation is held constant.
