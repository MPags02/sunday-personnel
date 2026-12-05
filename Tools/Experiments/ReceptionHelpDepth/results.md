# Tackle help by reception depth

The 25–29 air-yard band had 10.12% credited tackle help versus 9.92% at 20–24 on the refit with the #427 shell landmarks. The difference was +0.21 percentage points, with a paired-seed bootstrap interval of −1.66 to +1.84. Both bands had more help than the corresponding 2021–25 NFL bands. The two intermediate reversals from 10–14 through 20–24 also had intervals that included zero on this engine.

Each arm replayed eight identical regular-season schedules for 2,176 games. A credited tackle or assist puts a non-scoring, non-fumble completion in the denominator. A second tackle credit marks help. Game data came from the released gamebook format. The same eligibility rules were applied to 1,359 NFL regular-season games. The four engine revisions and the reproducible geometry trace are pinned in the [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47519813085). NFL source is the [nflverse play-by-play release](https://github.com/nflverse/nflverse-data/releases/tag/pbp).

| Air yards | #394 contact hold | Contact + #427 | Refit + contact | Refit + contact + #427 | NFL 2021–25 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0–4 | 13.21% | 13.39% | 12.80% | 13.22% | 19.88% |
| 5–9 | 9.13% | 10.93% | 9.06% | 10.30% | 18.20% |
| 10–14 | 7.53% | 10.11% | 8.29% | 10.66% | 12.86% |
| 15–19 | 8.39% | 10.44% | 8.71% | 11.86% | 10.93% |
| 20–24 | 8.49% | 10.67% | 9.04% | 9.92% | 7.40% |
| 25–29 | 8.68% | 12.93% | 8.46% | 10.12% | 5.76% |
| 30–39 | 5.75% | 7.96% | 8.56% | 9.45% | 5.21% |
| 40+ | 1.69% | 4.45% | 0.90% | 3.77% | 5.14% |

| Engine | 25–29 less 20–24, pp | 95% interval, pp |
| --- | ---: | ---: |
| #394 contact hold | +0.18 | −2.14 to +2.59 |
| Contact + #427 | +2.26 | +0.88 to +3.31 |
| Refit + contact | −0.58 | −2.19 to +0.95 |
| Refit + contact + #427 | +0.21 | −1.66 to +1.84 |

The #427 change in this gap was +2.07 pp on the contact engine (−0.38 to +4.25) and +0.79 pp with the refit (−2.17 to +3.39), using the same resampled schedule seeds between arms. The NFL pooled difference was −1.64 pp (98 of 1,325 and 33 of 573). It reversed in 2022 (+1.58 pp) and 2024 (+0.08 pp).

## Hold timing and safety distance

On the refit with the #427 shell landmarks, trailing first contacts held longer than square first contacts. At 20–24 yards, their means were 0.872 and 0.685 seconds. At 25–29, the means were 0.887 and 0.685 seconds. Trailing contacts accounted for 390 of 565 traced holds and 348 of 483 respectively. Across all traced holds, the mean fell from 0.832 to 0.822 seconds between the bands.

| Air yards | Trace with a supporting safety | Projected safety gap at catch | Projected gap at first wrap |
| --- | ---: | ---: | ---: |
| 20–24 | 379 | 7.79 yd | 6.61 yd |
| 25–29 | 339 | 7.58 yd | 6.66 yd |

The catch gap fell by 0.21 yards and the projected first-wrap gap was effectively flat. The first trace's geometry captured the starting landmark on the deep path. The repeat run records the distance calculated by the engine's pursuit model at both times, and keeps the starting landmark separately. The box-score counts and hold means were identical in both runs. [First replay](https://github.com/MPags02/sunday-personnel/actions/runs/47519125198) · [Corrected trace and summary artifact](https://github.com/MPags02/sunday-personnel/actions/runs/47519813085/artifacts/15933070276)

Replaying clean holds without their duration cap within the existing pursuit model admitted 19 additional helpers among 565 traced holds at 20–24 and 21 among 483 at 25–29. That experiment reuses the original primary contact and candidates. It measures sensitivity to hold duration within those plays.

Keep #440 open for a confirmation replay after #427 lands. The refit with the shell landmarks still shows heavier deep help than the NFL pool and light help at 0–9. #439 tracks underneath volume. This review adds the matched replay and telemetry with no gameplay change or release entry.
