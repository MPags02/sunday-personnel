# Week and spring quote timings after the primary #445 changes

Both Apple Silicon comparisons use seed 64511 on the same projected primary `b7eac855`, with the same compiler compatibility adjustments on both arms. Each phase used fresh processes and alternated arm order. Every matched full post-phase career was byte-identical. The two candidates were independent against the same source. They ran on separate hosted machines, so only within-run paired timings are comparable. [Deferred weekly quotes](https://github.com/MPags02/sunday-personnel/actions/runs/47648090756/job/146077607072) · [Passing-support reads](https://github.com/MPags02/sunday-personnel/actions/runs/47658427376/job/146110162488)

| Exact season-30 checkpoint | Baseline median | Candidate median | Median paired change | 95% paired interval | Candidate faster |
| --- | ---: | ---: | ---: | ---: | ---: |
| Defer weekly quotes, scheduled review | 0.552 s | 0.490 s | −25 ms | −212 to +145 ms | 5/9 |
| Defer weekly quotes, injury-only review | 1.498 s | 1.490 s | −63 ms | −288 to +114 ms | 7/9 |
| Reuse passing support, scheduled review | 0.498 s | 0.482 s | −8 ms | −133 to +33 ms | 6/9 |
| Reuse passing support, injury-only review | 1.316 s | 1.366 s | +16 ms | −33 to +120 ms | 3/9 |
| Reuse passing support, six spring rounds | 6.593 s | 6.547 s | +33 ms | −1,083 to +1,313 ms | 4/9 |

Intervals use 10,000 paired resamples and the median of each resample. The season-one single pairs also matched complete careers. Their elapsed times ranged in both directions for the deferred candidate, and all three single measurements were slower with passing-support reuse. Both candidates passed 41 focused core tests, including the two unchanged pressure references. [Deferred core](https://github.com/MPags02/sunday-personnel/actions/runs/47648090756/job/146077607311) · [Passing-support core](https://github.com/MPags02/sunday-personnel/actions/runs/47658427376/job/146110162220)

The injury-only deferred review has the largest favorable estimate, and its interval still crosses zero. Leave both candidates outside the release queue. The current primary and draft fallback keep their existing slots. [Issue #445](https://github.com/MPags02/sunday-personnel/issues/445)
