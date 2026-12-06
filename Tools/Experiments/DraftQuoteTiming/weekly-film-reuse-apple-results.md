# Weekly replacement quote film reuse on Apple Silicon

The [matched Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/47633796173/job/146032140306) compared the queued market revision `b1d35359` with the [extra film-reuse change](https://github.com/MPags02/sunday-personnel/commit/592739fff82cb2a06ef123f30258c15494f50173). Both arms used the same compiler setup, career seed 64511 and identical starting checkpoints for each weekly workload. Trial order alternated. The complete resulting career matched byte for byte in every trial.

| Career season | Week | Trials per arm | Baseline median | Reuse median | Median paired change | Reuse trials slower |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Scheduled | 1 | 0.414 s | 0.361 s | -53 ms | 0 |
| 1 | Injury-only | 1 | 1.659 s | 1.670 s | 10 ms | 1 |
| 30 | Scheduled | 9 | 0.520 s | 0.618 s | 72 ms | 7 |
| 30 | Injury-only | 9 | 1.494 s | 1.754 s | 211 ms | 6 |

The season-one runs verify the harness and saved state. At season 30 the proposed reuse slowed scheduled weeks in seven of nine trials and injury-only weeks in six of nine trials. Keep the existing weekly implementation from the primary batch. The separate draft-price change has its own matched timing evidence and release prerequisites. [Earlier weekly comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47615617064/job/145974969284) · [Draft-only timing report](https://github.com/MPags02/sunday-personnel/blob/1a17ea956153f8de8a0f46a1a1d8010f8ad7310b/Tools/Experiments/DraftQuoteTiming/native-fallback-report.md)
