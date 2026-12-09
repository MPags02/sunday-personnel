# Running-back speed on the same released handoffs

Eight released careers supplied 152 prior lead-back moves and 32,510 credited handoffs. Each replay starts with the actual called run, original opponent and starting draw state. Modified plays run on a copy of the game, and the released handoff advances the simulated season. All four established full and mixed power profiles matched their earlier results.

| Rating change | Incoming minus outgoing yards per carry [95% interval] | Transfer-quality slope [95% interval] |
| --- | ---: | ---: |
| Full gap | +0.277 [+0.171, +0.409] | +0.511 [+0.457, +0.566] |
| Power | +0.166 [+0.098, +0.253] | +0.303 [+0.252, +0.360] |
| Speed | +0.054 [+0.002, +0.106] | +0.131 [+0.096, +0.166] |
| Other ratings | +0.057 [+0.031, +0.090] | +0.077 [+0.063, +0.096] |

Each rating group receives its average effect over every order of substitution. Moves carry equal weight. The transfer-quality slope relates the observed outcome change to the prior difference between the arriving and departing backs. Resampling the eight careers gives the intervals.

| Result with both full profiles replayed five speed points lower | Paired change [95% interval] |
| --- | ---: |
| Yards per carry | −0.079 [−0.090, −0.068] |
| Yards before a marked contact per carry | +0.002 [−0.000, +0.004] |
| Yards after a marked contact per carry | −0.009 [−0.014, −0.006] |
| Yards from carries without a recorded contact spot per carry | −0.072 [−0.082, −0.062] |
| Gains of 20 or more yards per 100 carries | −0.225 [−0.283, −0.167] |
| First-contact escapes per 100 carries | −0.116 [−0.166, −0.081] |

The five-point trial measured the direct yardage cost on previously called runs. Most of the loss came from runs without a recorded contact spot, and long gains became less frequent. A missing spot describes the chart record. Each incoming or outgoing profile is compared with its own slower replay before their results are averaged.

Power still accounts for the largest share of the same-handoff transfer-quality slope for [#314](https://github.com/MPags02/sunday-personnel/issues/314). The live [#381 annual aging comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48159346576) measures how that separate fix affects rosters, usage and rushing over full careers.

## Verification

All five ZIP digests matched. The checked reducer reproduced the hosted table byte for byte. A separate calculation using subset weights, covariance slopes and career-resampled intervals matched all 30 rows. The original game ledgers and the repeated first career also passed the hosted comparisons. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/48160775461) · [Reducer on the checked observer](https://github.com/MPags02/sunday-personnel/blob/e888e2bcfb8fc5ffe4084d88a9765a8f330e1447/Tools/Experiments/RushingCareerDrift/attribute-transfer-speed.py)

| Archived evidence | Artifact ID | ZIP SHA-256 |
| --- | ---: | --- |
| Prior power comparison, first four careers | 16187157155 | `87ccbd21773b516f08155bd5d14261323ec4ddbb79d33fe16e856f38ee3a9a19` |
| Prior power comparison, second four careers | 16186736034 | `d64dd2c16b8fb355b01e189679e85c07f1c671b3d3ed458a6f4bdc8ac2d0d17e` |
| Speed replay, first four careers | 16219733879 | `4f8790451776cb678b5d3562abfa59c525d5bb1ccfd7f491e91c1101750f9e14` |
| Speed replay, second four careers | 16220092028 | `2b8f46d403546475847b3a167dbff60523ff811d47cff50504a3e50d2627ae2d` |
| Hosted report | 16219219237 | `f3320d27757af6812f2ee27fcb0d93be63e893989717049b05ab8c8d2653e331` |
