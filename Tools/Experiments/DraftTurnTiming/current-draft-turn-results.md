# Current-main draft timings by GM turn

Three pairs at each age used the same checkpoint and produced byte-identical complete drafts.
Phase times exclude calls attributed to another measured phase. Samples come from one seeded career.

## Age 1 — Ordinary turns

21 matched turns. Plain median 48.347 ms. Profiled median 45.129 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Score draft rooms | 11.516 | 26.42% | 35445 |
| Evaluate clock offers | 10.032 | 23.01% | 597 |
| Advance rival selections | 8.352 | 19.16% | 21 |
| Scan affordable veterans | 7.946 | 18.23% | 1227 |
| Build rival scouting reads | 2.852 | 6.54% | 510 |
| File selections | 1.044 | 2.39% | 597 |
| Assess trade proposals | 0.657 | 1.51% | 171 |
| Initialize pick prices | 0.618 | 1.42% | 21 |
| Check trade funding | 0.482 | 1.11% | 105 |
| Time outside named phases | 0.097 | 0.22% | — |

## Age 1 — Final turn

3 matched turns. Plain median 221.082 ms. Profiled median 202.336 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Assess trade proposals | 132.771 | 61.03% | 2811 |
| Run seller desk | 27.187 | 12.50% | 3 |
| Advance rival selections | 16.872 | 7.76% | 3 |
| Run offseason trade desk | 16.721 | 7.69% | 3 |
| Execute camp training | 15.107 | 6.94% | 3 |
| Scan affordable veterans | 4.037 | 1.86% | 102 |
| Score draft rooms | 3.420 | 1.57% | 402 |
| Initialize pick prices | 0.734 | 0.34% | 3 |
| Evaluate clock offers | 0.274 | 0.13% | 12 |
| File selections | 0.207 | 0.10% | 15 |
| Build rival scouting reads | 0.165 | 0.08% | 12 |
| Time outside named phases | 0.045 | 0.02% | — |

## Age 30 — Ordinary turns

33 matched turns. Plain median 262.384 ms. Profiled median 277.854 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Scan affordable veterans | 214.811 | 87.72% | 1734 |
| Score draft rooms | 10.400 | 4.25% | 42456 |
| Evaluate clock offers | 8.088 | 3.30% | 744 |
| Advance rival selections | 7.090 | 2.90% | 33 |
| Build rival scouting reads | 2.236 | 0.91% | 654 |
| File selections | 0.992 | 0.41% | 744 |
| Initialize pick prices | 0.667 | 0.27% | 33 |
| Assess trade proposals | 0.276 | 0.11% | 129 |
| Check trade funding | 0.213 | 0.09% | 72 |
| Time outside named phases | 0.105 | 0.04% | — |

## Age 30 — Final turn

3 matched turns. Plain median 389.717 ms. Profiled median 380.851 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Run seller desk | 97.243 | 25.54% | 3 |
| Run offseason trade desk | 92.148 | 24.20% | 3 |
| Assess trade proposals | 83.658 | 21.97% | 2523 |
| Scan affordable veterans | 70.558 | 18.53% | 111 |
| Advance rival selections | 16.191 | 4.25% | 3 |
| Execute camp training | 16.111 | 4.23% | 3 |
| Score draft rooms | 3.433 | 0.90% | 720 |
| Initialize pick prices | 0.589 | 0.15% | 3 |
| File selections | 0.377 | 0.10% | 24 |
| Evaluate clock offers | 0.232 | 0.06% | 21 |
| Build rival scouting reads | 0.147 | 0.04% | 21 |
| Time outside named phases | 0.038 | 0.01% | — |

The [hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/48011228420) used exact released engine `26b041c2` with scratch-only instrumentation. The archived report artifact SHA-256 was `aeafcb4457d2a68c1bbca31579bf858f9f71a01686e8aa7fbc21aa303390c5c0`. The 12 compact timings reconcile to the same round-by-round picks and settled save within each pair.

The ordinary age-30 turns spent 214.811 ms per profiled turn in affordable-veteran scans, 87.72% of measured time. During the final age-30 turn, the seller and offseason trade desks together accounted for 49.74%, with trade assessments accounting for another 21.97% of exclusive time. The reported latency characterizes one seeded fixture at each age. Compare the measured draft-film review on a broader age-30 sample before choosing a further hot-path change.
