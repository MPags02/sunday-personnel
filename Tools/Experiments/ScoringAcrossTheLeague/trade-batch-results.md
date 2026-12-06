# Scoring after the Mac rival-trade release

The released batch raised average scoring by 0.263 points per club-game in the original cohort and 0.135 in the independent cohort. The independent interval includes zero. Across both cohorts, club seasons below 236 rose from 215 to 244, and those below 200 went from 112 to 114. The lower tail still needs work. Weeks 8–9 account for the extra transactions, moving 68 more receivers in total across the 48 calendars.

The two engine arms use the same 48 opening-day calendars, 24 in each cohort, for 13,056 regular-season fixtures per arm. The first cohort reuses the baseline seeds and the held-out cohort uses different seeds. Every arm preserves the same schedule, human club and opening offensive grade for each matched league. Every scoreline in Weeks 1–7 is identical. Changes first appear in Week 8 when the two trade paths diverge. Each cohort’s first calendar reproduced the exact report on a second run of each engine. The instrumented observer matches every newly committed regular-season CPU trade to the journal and reconciles all club points to final fixture scores.

The before arm is [1159829f](https://github.com/MPags02/sunday-personnel/commit/1159829fc739dc2925e785ba6c316a0b0c161278). The after arm is the [released trade batch 9b3b3638](https://github.com/MPags02/sunday-personnel/compare/1159829fc739dc2925e785ba6c316a0b0c161278...9b3b36388787689161e8ab136d9008ebd77f940b). The [original run](https://github.com/MPags02/sunday-personnel/actions/runs/47675226088) supplied the before calendars. The [recovery run](https://github.com/MPags02/sunday-personnel/actions/runs/47677330991) reproduced the after calendars under the same compiler image and ran the paired comparison. The original artifact upload retained only the before files. See [#123](https://github.com/MPags02/sunday-personnel/issues/123) for the archived NFL scoring benchmarks.

## Regular-season scoring

| Cohort | Points per club-game | Paired mean change and 95% interval | Club seasons under 200 | Club seasons under 236 | Minimum season points | Changed scorelines |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Matched | 19.958 → 20.221 | +0.263 [+0.110, +0.451] | 56 → 54 | 107 → 121 | 88 → 83 | 3867 |
| Held-out | 20.330 → 20.465 | +0.135 [-0.014, +0.281] | 56 → 60 | 108 → 123 | 75 → 87 | 3844 |

Each cohort has 768 club seasons. The interval resamples entire paired calendars 6,000 times. The two cutoff values are strict. The NFL reference range in #123 is 21.77 to 23.01 points per club-game and the lowest team total in that comparison was 236 points.

## Clubs grouped by opening offensive strength

| Cohort | Opening offense quartile | Points per club-game | Club seasons under 200 | Club seasons under 236 |
| --- | ---: | ---: | ---: | ---: |
| Matched | 1 | 15.315 → 15.408 | 45 → 40 | 70 → 79 |
| Matched | 2 | 18.491 → 18.817 | 9 → 10 | 28 → 31 |
| Matched | 3 | 21.331 → 21.710 | 1 → 4 | 8 → 10 |
| Matched | 4 | 24.693 → 24.949 | 1 → 0 | 1 → 1 |
| Held-out | 1 | 15.476 → 15.536 | 45 → 45 | 73 → 83 |
| Held-out | 2 | 19.116 → 19.182 | 10 → 13 | 27 → 27 |
| Held-out | 3 | 21.625 → 21.790 | 1 → 1 | 8 → 11 |
| Held-out | 4 | 25.102 → 25.352 | 0 → 1 | 0 → 2 |

Opening strength is the total projection grade across the 11 starting offensive players, divided into four equal groups in each starting league. Quartile 1 has the lowest opening grades. The same teams stay in their original groups in both arms.

## Recorded regular-season trades

| Cohort | Week | Trades | Players moved | Receivers moved |
| --- | ---: | ---: | ---: | ---: |
| Matched | All | 275 → 756 | 370 → 930 | 54 → 87 |
| Matched | 2 | 70 → 70 | 107 → 107 | 22 → 22 |
| Matched | 4 | 69 → 69 | 84 → 84 | 13 → 13 |
| Matched | 6 | 68 → 68 | 90 → 90 | 11 → 11 |
| Matched | 8 | 68 → 290 | 89 → 345 | 8 → 20 |
| Matched | 9 | 0 → 259 | 0 → 304 | 0 → 21 |
| Held-out | All | 277 → 740 | 374 → 919 | 51 → 86 |
| Held-out | 2 | 71 → 71 | 106 → 106 | 23 → 23 |
| Held-out | 4 | 71 → 71 | 91 → 91 | 7 → 7 |
| Held-out | 6 | 68 → 68 | 83 → 83 | 11 → 11 |
| Held-out | 8 | 67 → 283 | 94 → 340 | 10 → 27 |
| Held-out | 9 | 0 → 247 | 0 → 299 | 0 → 18 |

## Featured-game red-zone drives

| Cohort | Featured games per arm | Drives with a snap inside the 20 | Share of all drives reaching that point | Offensive touchdowns per reached drive |
| --- | ---: | ---: | ---: | ---: |
| Matched | 408 | 2347 → 2380 | 25.48% → 25.77% | 59.99% → 59.24% |
| Held-out | 408 | 2387 → 2304 | 26.35% → 25.30% | 58.65% → 58.16% |

The possession chart covers the 17 featured games per calendar and both sides of each game. League points include all regular-season games.

The tables isolate the results of the released trade batch as a whole. Individual trades and the engine decisions accompanying roster changes need separately controlled replays to attribute their scoring effects.

Machine-readable results are in [trade-batch-scoring.json](trade-batch-scoring.json). The hosted report SHA-256 is b8ec0098f313db0df61dda7d960419e50ee8c2e6989f0a99988542a8222b8664.
