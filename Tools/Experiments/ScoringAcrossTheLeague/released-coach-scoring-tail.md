# Opening-season scoring after the head-coach release

Scoring fell in both cohorts. The opening-week decline was larger than the full-season decline in both samples. Across 48 matched opening calendars, club seasons below 200 grew from **182 to 186** and those below 236 from **321 to 334**.

The comparison uses published 26b041c2 and cc15086c, which includes the head-coach release and other changes. The pre-coach cohort was recorded on 838e47a2, which has the same core sources as 26b041c2. Each release contributes 13,056 regular-season games. Paired intervals resample whole calendars.

| Cohort | Points per club-game | Paired season change [95% interval] | Paired Week 1 change [95% interval] | Club seasons below 200 | Club seasons below 236 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Matched | 19.164 → 18.644 | -0.520 [-0.756, -0.274] | -0.809 [-1.530, -0.081] | 93 → 96 | 163 → 174 |
| Held-out | 19.314 → 19.035 | -0.279 [-0.588, +0.021] | -1.309 [-2.007, -0.638] | 89 → 90 | 158 → 160 |

## By opening offensive strength

| Cohort | Opening offense quartile | Points per club-game | Club seasons below 200 | Club seasons below 236 |
| --- | ---: | ---: | ---: | ---: |
| Matched | 1 | 14.571 → 14.254 | 62 → 65 | 93 → 100 |
| Matched | 2 | 17.419 → 16.893 | 24 → 25 | 47 → 53 |
| Matched | 3 | 20.808 → 20.175 | 6 → 5 | 19 → 17 |
| Matched | 4 | 23.858 → 23.254 | 1 → 1 | 4 → 4 |
| Held-out | 1 | 14.240 → 14.104 | 64 → 60 | 96 → 97 |
| Held-out | 2 | 18.281 → 17.687 | 20 → 23 | 42 → 42 |
| Held-out | 3 | 20.490 → 20.413 | 5 → 6 | 16 → 17 |
| Held-out | 4 | 24.246 → 23.938 | 0 → 1 | 4 → 4 |

Opening-offense quartile one is the weakest. Its combined sub-200 count moved from 126 to 125 while its sub-236 count moved from 189 to 197. The sub-200 change across both cohorts reflects movement across several strength groups.

## Scoring production and featured possessions

| Cohort | Pass TD per club-game | Rush TD per club-game | Field goals per club-game | TD on possessions reaching the 20 | Third-down conversions |
| --- | ---: | ---: | ---: | ---: | ---: |
| Matched | 1.131 → 1.096 | 0.858 → 0.838 | 1.546 → 1.503 | 55.01% → 53.60% | 36.41% → 37.30% |
| Held-out | 1.155 → 1.129 | 0.881 → 0.867 | 1.509 → 1.498 | 55.32% → 55.79% | 37.43% → 38.46% |

The held-out interval for the full-season mean spans zero. The matched and held-out calendars both show a larger decline in Week 1. The separate six-season cohort found little change across all six career ages. These studies cover different seeds and exposure windows. [Six-season scoring report](https://github.com/MPags02/sunday-personnel/blob/fd2262b12c34611f2c7d85a5435056628b9e189b/Tools/Experiments/ScoringAcrossTheLeague/released-coach-scoring.md)

## Verification

The archived reducer reproduced the hosted report byte for byte. The fixture and club score totals and both scoring cutoffs were also recomputed from the raw seasons. [Pre-coach run](https://github.com/MPags02/sunday-personnel/actions/runs/47989486913) [Current run](https://github.com/MPags02/sunday-personnel/actions/runs/48145968106)

| Arm | Shard | Artifact ID | ZIP SHA-256 |
| --- | --- | ---: | --- |
| before | matched-first | 16137695754 | `dd4f45131d488b3b0f75f94a89aea359da8ae5fb9fc4c69f78e73ffa989f2087` |
| before | matched-second | 16136847160 | `a6d03f5fdf7082b4eedc58b12ff78c37c91cc056a6696aab2f3db06b3d201353` |
| before | heldout-first | 16136742960 | `6faa2c31f90fb9140153845afab38d5cc473a20cdbf0b65239629f7df6ed673b` |
| before | heldout-second | 16136888575 | `67323298ba4aa0e93a68baa0ef2f38e4b2aa21a822a021a6cb6ca494ea2e1d7b` |
| after | matched-first | 16210650365 | `1718420a061f57cc73451be688393e874175f7c682573d41e6662601006ff90d` |
| after | heldout-first | 16208783960 | `0fa358fbc3e45e9d421c261e746dc69f7482cadee5cfda0cb5bad257fe396151` |
| after | heldout-second | 16209765929 | `f109093940345531e140ec49dd1d6c1c130705df7f1dcd5e0a35d735527ff202` |
| after | matched-second | 16210256479 | `eea48c536c1e07a083ae0a24db253cec082ba14870d4658a7575c61507e83437` |
| after | Hosted comparison | 16208584456 | `16ee2ef858ac8127f63916835ec756c394aaf60fc109dfbb29d4b60009b74cfe` |
