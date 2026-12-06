# Complete offseason timing on Apple Silicon (#445)

The [matched Apple run](https://github.com/MPags02/sunday-personnel/actions/runs/47668216491/job/146140999629) compared the preceding public engine `6b137cab`, the [shipped market and draft changes](https://github.com/MPags02/sunday-personnel/commit/69f8e2e145f8ba4a7483e458d381745d197e4b7e), and the [retention follow-up](https://github.com/MPags02/sunday-personnel/commit/d2cdde5800f5e4111ee6e2c7e9a05b17b0deac16). The engines started from the same offseason checkpoints generated with seed 64511. Each trial ended with a byte-identical next-season career. The season-30 comparison used all six trial orders, with one season-one preflight per engine.

| Workload | Trials per engine | Earlier median | Shipped median | Retention median | Paired shipped change | Paired retention change from shipped |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Season 1 full offseason | 1 | 7.720 s | 6.766 s | 7.970 s | -0.953 s | +1.204 s |
| Season 30 full offseason | 6 | 20.050 s | 13.564 s | 13.925 s | -6.301 s | +0.633 s |
| Season 30 retention | 6 | 0.526 s | 0.432 s | 0.465 s | -0.076 s | +0.036 s |
| Season 30 open free agency | 6 | 0.078 s | 0.061 s | 0.051 s | -0.017 s | -0.014 s |
| Season 30 six bidding rounds | 6 | 9.871 s | 6.196 s | 6.684 s | -3.874 s | +0.485 s |
| Season 30 open draft | 6 | 0.385 s | 0.215 s | 0.253 s | -0.148 s | +0.021 s |
| Season 30 gm draft picks | 6 | 5.817 s | 2.861 s | 2.974 s | -2.644 s | +0.038 s |
| Season 30 exhibitions | 6 | 0.660 s | 0.683 s | 0.643 s | -0.003 s | +0.007 s |
| Season 30 cutdown | 6 | 0.014 s | 0.012 s | 0.012 s | -0.002 s | +0.000 s |
| Season 30 opening-day rollover | 6 | 2.871 s | 2.916 s | 2.954 s | -0.035 s | +0.169 s |

The shipped change sped up every season-30 offseason pair, with a median paired saving of 6.30 seconds. The largest reductions came from the six bidding rounds and the GM's draft picks. Opening-day rollover was close to the earlier engine.

The separate retention candidate saved about 14 ms while opening free agency, and its complete season-30 offseason was faster than the shipped engine in three of six pairs. The median paired result was 633 ms slower across the full offseason. Keep this retention candidate outside the release queue. The [30 focused core cases](https://github.com/MPags02/sunday-personnel/actions/runs/47668216491/job/146140999772), including both unchanged pressure references, passed.
