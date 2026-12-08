# Running-back power on the same released handoffs

Reproduced both original profiles on 32,510 credited handoffs across 152 moves and eight careers. Power averages the effect of swapping power in each of the two skill contexts. The remaining skills receive the rest of the same-play gap. Each move has equal weight. Intervals resample full careers.

| Yardage measure | Ratings contribution | Incoming − outgoing YPC | Transfer-quality slope |
| --- | --- | ---: | ---: |
| Total yardage | Full gap | +0.277 | +0.511 [+0.457, +0.566] |
| Total yardage | Power | +0.166 | +0.303 [+0.252, +0.360] |
| Total yardage | Other ratings | +0.111 | +0.208 [+0.178, +0.236] |
| Before marked contact | Full gap | +0.047 | +0.068 [+0.053, +0.087] |
| Before marked contact | Power | +0.000 | +0.000 [+0.000, +0.000] |
| Before marked contact | Other ratings | +0.047 | +0.068 [+0.053, +0.087] |
| After marked contact | Full gap | +0.161 | +0.311 [+0.259, +0.370] |
| After marked contact | Power | +0.164 | +0.298 [+0.248, +0.354] |
| After marked contact | Other ratings | -0.003 | +0.013 [-0.000, +0.024] |
| No recorded contact spot | Full gap | +0.070 | +0.132 [+0.106, +0.157] |
| No recorded contact spot | Power | +0.002 | +0.005 [+0.004, +0.006] |
| No recorded contact spot | Other ratings | +0.068 | +0.128 [+0.101, +0.152] |

The contact split uses each replay's own marked spot. Carries without a charted spot contribute to unmarked yards. Call selection, opponent and future possessions follow the released game.

Both original inputs and all three new archives passed SHA-256 checks. The reducer reproduced the hosted table byte for byte, and an independent calculation matched every mean and slope. [Hosted replay and artifacts](https://github.com/MPags02/sunday-personnel/actions/runs/48098377981)
