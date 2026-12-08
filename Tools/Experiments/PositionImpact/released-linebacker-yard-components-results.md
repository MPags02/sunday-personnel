# Linebacker position value on current main

Each profile covers the same 272 matched fixtures, with the selected starter, venue and opponent fixed within each game.
The game advances normally in every profile. Yard components are recorded by play outcome.

| Upgrade | Opponent YPC change | Before marked contact per carry | After marked contact per carry | Yards on unmarked carries per carry | Marked carries per 100 | Selected LB first contacts per 100 | Selected LB first-contact escapes (pp) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Awareness only | -0.085 | -0.075 | -0.012 | +0.003 | +0.121 | +5.811 | -0.135 |
| Power and technique | -0.215 | -0.007 | -0.227 | +0.020 | +0.267 | +0.782 | -4.784 |
| All elite skills | -0.366 | -0.116 | -0.314 | +0.064 | +0.160 | +8.264 | -5.190 |

The separate legacy summary includes game-margin results and calendar-cluster intervals.

## Calendar-level uncertainty

| Upgrade | Change in opponent YPC | Calendar bootstrap 95% interval |
| --- | ---: | ---: |
| Awareness only | -0.085 | -0.222 to +0.044 |
| Power and technique | -0.215 | -0.330 to -0.100 |
| All elite skills | -0.366 | -0.537 to -0.210 |

Power and technique produced the clearer run-defense result among the separate upgrades. The largest yardage change in that arm came after marked contact. Awareness-only changed who made first contact more often, and its opponent YPC interval includes zero. The profiles follow their own game timelines. The contact components describe observed outcomes within each arm.


## Reproduction

[Hosted run 48020519562](https://github.com/MPags02/sunday-personnel/actions/runs/48020519562/job/147320177045) ran [Experiment source](https://github.com/MPags02/sunday-personnel/commit/a91f923a35b8d44f2ec35634032136f60ede77ee) against [Released engine 26b041c2](https://github.com/MPags02/sunday-personnel/commit/26b041c2f26ea7e7faf2d0eb7f3713ee159b0535). Artifact `16149648460` is 1,956 bytes with SHA-256 `67849fd47eb59bf5a0a4015c44e94810ccbaa561fd1e7ada7943fee78a36ded0`.

The hosted run checks a byte-identical repeat of the first fixture and 1,088 ledger rows. The published rows match the runner output. Opponent YPC and linebacker first contacts also match the rounded values in the compact JSON. The raw ledger stayed in runner scratch. Its SHA-256 was `19080d6f2a1ea9033c053af5e2ea5825bc770736d9aeb12c4f6960c6ce73ba46`.
