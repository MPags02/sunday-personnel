# Spring signing room reuse on Apple Silicon

The [matched Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/47664908111/job/146130557649) compared baseline `b7eac855` with the [signing room reuse change](https://github.com/MPags02/sunday-personnel/commit/3bdd8f5e17a76ef71d0729d0c127571be943aef7). Both arms used Swift 6.3.3, career seed 64511 and identical starting checkpoints. Trial order alternated. Every resulting career matched byte for byte within its checkpoint group.

| Career season | Workload | Trials per arm | Baseline median | Reuse median | Median paired change | Reuse trials slower |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Scheduled week | 1 | 0.336 s | 0.336 s | -0.2 ms | 0 |
| 1 | Injury-only week | 1 | 1.548 s | 1.658 s | +110.5 ms | 1 |
| 1 | Six spring rounds | 1 | 1.411 s | 1.314 s | -96.1 ms | 0 |
| 30 | Scheduled week | 9 | 0.529 s | 0.563 s | +65.3 ms | 6 |
| 30 | Injury-only week | 9 | 1.270 s | 1.262 s | +6.0 ms | 6 |
| 30 | Six spring rounds | 9 | 5.784 s | 5.576 s | -217.8 ms | 1 |

At season 30, the shared cap calculation saved a median 218 ms across six spring offers, with a speedup in eight of nine pairs. Scheduled weeks took a median 65 ms longer, while injury-only weeks were close to the baseline. Season one had one trial per workload to verify the harness and career state. Keep this commit out of the release queue. A future candidate should confine the reuse to spring planning and verify that scheduled-week timing holds when measured against current main.

The complete-offseason comparison covers a separate retention change and the shipped market optimization. [Complete-offseason run](https://github.com/MPags02/sunday-personnel/actions/runs/47668216491)
