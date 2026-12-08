# Reuse game logs during weekly quarterback reviews

On the reopened Week 8 save, decoding 106 completed games took a median **38.342 ms**. Reusing their in-memory quarterback totals took **0.004 ms**. All ten warm-read pairs improved, with a paired median saving of **38.336 ms**. The release change retains the first read's calculation and stores the result outside Codable. [Hosted comparison and 23 passing tests](https://github.com/MPags02/sunday-personnel/actions/runs/47985342452/job/147204309409)

The released and revised reviews produced equal careers in all four complete review comparisons. The packed game log's keys and values matched before and after filling the cache. Both unchanged pressure reference suites passed. The initial Week 8 review started with an empty cache. Later reviews reused prior calculations and read the latest games. [Product review](https://github.com/MPags02/sunday-personnel/commit/51decacf0723b6743ae2514c4da2ce7da4d7adb3)

| Career week | Released review | Revised review | Observed saving |
| ---: | ---: | ---: | ---: |
| 8 | 1659.1 ms | 1654.6 ms | 4.5 ms |
| 9 | 1058.7 ms | 1017.0 ms | 41.6 ms |
| 10 | 532.1 ms | 481.0 ms | 51.1 ms |
| 11 | 954.3 ms | 912.4 ms | 42.0 ms |

The weekly rows each have one timed review per build on a single hosted Linux fixture. They cover the quarterback review, including any practice simulation it started. They do not measure the full advance-week action or timing on an iPhone.
