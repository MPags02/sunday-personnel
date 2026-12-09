# Verified prepared draft profile on Apple Silicon

This run measured one generated career at seasons 1 and 30 on the exact prepared engine at `0572cc1eb96b4ead810997e04069cc15955bee63`. That engine includes the reviewed spring roster, veteran film and medical summary preparation. It is a review stack. GitHub compared the plain and traced engines on the same checkpoint in three alternating pairs per age, with the same ordered selections and byte-identical completed careers across each pair and each repeat. [Apple job 147703744988](https://github.com/MPags02/sunday-personnel/actions/runs/48130121931/job/147703744988)

| GM draft action | Season 1 median | Season 30 median |
| --- | ---: | ---: |
| Ordinary turn | 57.490 ms | 383.219 ms |
| Final turn | 262.331 ms | 526.986 ms |

Medians above come from the plain runs. In the traced season-30 ordinary turns, club quotes took 55.16% of elapsed time and veteran ranking took another 21.55%. The tracing attributed 238,188 club quote calls across 30 ordinary turns. On the final turn, seller desk work, trade assessment and the offseason trade desk together accounted for 70.58% of measured time. These phase shares come from exclusive timers for one seed. They identify where to measure next and do not establish a speedup from any product change.

The compact artifact includes the timings, ordered picks and saved checkpoint digests. Its ZIP checksum was verified, the original reducer rebuilt the summary byte for byte, and a separate check reconciled all six ordered drafts, the GM turn counts and the late ordinary phase shares. [Artifact 16264504360](https://github.com/MPags02/sunday-personnel/actions/runs/48130121931/artifacts/16264504360)

Archive SHA-256 `c088a481298699cf4b19c7d01f9ae4a1e06f6541362581b2fe3a8c9e21af0249`.

## Original phase measurements

Three pairs at each age used the same checkpoint and produced byte-identical complete drafts.
Phase times exclude calls attributed to another measured phase. Samples come from one seeded career.

### Age 1 — Ordinary turns

21 matched turns. Plain median 57.490 ms. Profiled median 44.402 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Score draft rooms | 11.348 | 25.78% | 36129 |
| Evaluate clock offers | 10.818 | 24.57% | 600 |
| Advance rival selections | 8.504 | 19.32% | 21 |
| Prepare club quote roster | 3.261 | 7.41% | 1230 |
| Build rival scouting reads | 2.955 | 6.71% | 501 |
| Quote as club | 1.489 | 3.38% | 2460 |
| Quote as agent | 1.273 | 2.89% | 2460 |
| File selections | 1.176 | 2.67% | 600 |
| Initialize pick prices | 0.679 | 1.54% | 21 |
| Scan affordable veterans | 0.627 | 1.42% | 1230 |
| Assess trade proposals | 0.619 | 1.41% | 174 |
| Rank eligible veterans | 0.533 | 1.21% | 2460 |
| Check trade funding | 0.454 | 1.03% | 96 |
| Time outside named phases | 0.113 | 0.26% | — |
| Read contract priorities | 0.054 | 0.12% | 2460 |
| Count past titles | 0.033 | 0.08% | 2460 |
| Check veteran offer appeal | 0.032 | 0.07% | 2460 |
| Read medical summary | 0.030 | 0.07% | 4920 |
| Prepare veteran pool | 0.015 | 0.03% | 21 |
| Read public film | 0.009 | 0.02% | 126 |

### Age 1 — Final turn

3 matched turns. Plain median 262.331 ms. Profiled median 263.608 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Assess trade proposals | 152.904 | 59.83% | 3021 |
| Run seller desk | 40.688 | 15.92% | 3 |
| Advance rival selections | 18.332 | 7.17% | 3 |
| Run offseason trade desk | 15.086 | 5.90% | 3 |
| Execute camp training | 14.071 | 5.51% | 3 |
| Score draft rooms | 5.463 | 2.14% | 1326 |
| Prepare club quote roster | 2.567 | 1.00% | 123 |
| Quote as club | 1.161 | 0.45% | 246 |
| Evaluate clock offers | 1.124 | 0.44% | 36 |
| Quote as agent | 0.945 | 0.37% | 246 |
| File selections | 0.807 | 0.32% | 39 |
| Initialize pick prices | 0.632 | 0.25% | 3 |
| Build rival scouting reads | 0.623 | 0.24% | 36 |
| Scan affordable veterans | 0.585 | 0.23% | 126 |
| Rank eligible veterans | 0.389 | 0.15% | 246 |
| Time outside named phases | 0.056 | 0.02% | — |
| Read contract priorities | 0.040 | 0.02% | 246 |
| Count past titles | 0.024 | 0.01% | 246 |
| Read medical summary | 0.024 | 0.01% | 492 |
| Check veteran offer appeal | 0.024 | 0.01% | 246 |
| Prepare veteran pool | 0.009 | 0.00% | 3 |
| Read public film | 0.005 | 0.00% | 18 |

### Age 30 — Ordinary turns

30 matched turns. Plain median 383.219 ms. Profiled median 400.411 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Quote as club | 195.984 | 55.16% | 238188 |
| Rank eligible veterans | 76.576 | 21.55% | 20538 |
| Quote as agent | 24.689 | 6.95% | 20538 |
| Score draft rooms | 12.527 | 3.53% | 43026 |
| Evaluate clock offers | 9.891 | 2.78% | 741 |
| Read medical summary | 8.864 | 2.49% | 258726 |
| Advance rival selections | 8.762 | 2.47% | 30 |
| Scan affordable veterans | 4.284 | 1.21% | 1641 |
| Prepare club quote roster | 3.458 | 0.97% | 1467 |
| Build rival scouting reads | 2.866 | 0.81% | 657 |
| Read public film | 2.148 | 0.60% | 15330 |
| File selections | 1.447 | 0.41% | 741 |
| Count past titles | 1.356 | 0.38% | 20538 |
| Initialize pick prices | 0.806 | 0.23% | 30 |
| Read contract priorities | 0.418 | 0.12% | 20538 |
| Assess trade proposals | 0.309 | 0.09% | 123 |
| Check veteran offer appeal | 0.276 | 0.08% | 20538 |
| Check trade funding | 0.251 | 0.07% | 69 |
| Prepare veteran pool | 0.249 | 0.07% | 30 |
| Time outside named phases | 0.167 | 0.05% | — |

### Age 30 — Final turn

3 matched turns. Plain median 526.986 ms. Profiled median 571.888 ms.

| Phase | Mean ms per turn | Share of measured turn time | Call count |
| --- | ---: | ---: | ---: |
| Run seller desk | 155.303 | 27.25% | 3 |
| Assess trade proposals | 139.373 | 24.46% | 3432 |
| Run offseason trade desk | 107.512 | 18.87% | 3 |
| Quote as club | 77.867 | 13.66% | 9708 |
| Rank eligible veterans | 25.195 | 4.42% | 672 |
| Advance rival selections | 20.744 | 3.64% | 3 |
| Execute camp training | 20.258 | 3.55% | 3 |
| Quote as agent | 7.680 | 1.35% | 672 |
| Score draft rooms | 4.869 | 0.85% | 852 |
| Read medical summary | 3.178 | 0.56% | 10380 |
| Scan affordable veterans | 1.778 | 0.31% | 114 |
| Read public film | 1.739 | 0.31% | 1533 |
| Prepare club quote roster | 1.230 | 0.22% | 48 |
| Initialize pick prices | 0.993 | 0.17% | 3 |
| File selections | 0.597 | 0.10% | 27 |
| Count past titles | 0.414 | 0.07% | 672 |
| Evaluate clock offers | 0.382 | 0.07% | 24 |
| Prepare veteran pool | 0.247 | 0.04% | 3 |
| Build rival scouting reads | 0.240 | 0.04% | 24 |
| Read contract priorities | 0.130 | 0.02% | 672 |
| Check veteran offer appeal | 0.086 | 0.02% | 672 |
| Time outside named phases | 0.057 | 0.01% | — |
