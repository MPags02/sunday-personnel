# Deferred weekly replacement valuations on Apple Silicon (#445)

The [paired Apple Silicon check](https://github.com/MPags02/sunday-personnel/actions/runs/47648090756/job/146077607072) compared the projected primary batch `b7eac855` with [the deferred weekly valuation candidate](https://github.com/MPags02/sunday-personnel/commit/5026b7f8f89ef89d15bdc0e4e37c5ea868b24ff0). Both arms used the same compiler and career checkpoints. The run alternated order, and every resulting complete career matched byte for byte. [All 41 focused cases](https://github.com/MPags02/sunday-personnel/actions/runs/47648090756/job/146077607311) passed, including unchanged pressure benchmarks.

| Season and workload | Trials per arm | Baseline median | Deferred median | Median paired change | Faster deferred trials |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1, scheduled review | 1 | 0.368 s | 0.483 s | +114.8 ms | 0 of 1 |
| 1, injury-only review | 1 | 2.324 s | 2.114 s | −210.3 ms | 1 of 1 |
| 30, scheduled review | 9 | 0.552 s | 0.490 s | −25.1 ms | 5 of 9 |
| 30, injury-only review | 9 | 1.498 s | 1.490 s | −63.2 ms | 7 of 9 |

Resampling the nine paired timings 10,000 times yields percentile intervals of −212.5 to +144.6 ms for scheduled reviews and −288.0 to +114.3 ms for injury-only reviews at age 30. The early runs each contain a single preflight. Keep this candidate in review while the existing spring and draft speedup follows the Mac release path. [Issue #445](https://github.com/MPags02/sunday-personnel/issues/445)
