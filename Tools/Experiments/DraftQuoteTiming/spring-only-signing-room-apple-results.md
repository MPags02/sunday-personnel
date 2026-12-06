# Spring-only signing-room cache on Apple Silicon

The [paired Apple run](https://github.com/MPags02/sunday-personnel/actions/runs/47673869021/job/146159031726) compared public [1159829f](https://github.com/MPags02/sunday-personnel/commit/1159829fc739dc2925e785ba6c316a0b0c161278) and [the spring-only change](https://github.com/MPags02/sunday-personnel/commit/c03cd7ce168e020974f932e754a2fd5452a4499d) with the same Apple build fixes on both sides. The benchmark used seed 64511 and identical starting checkpoints for both engines, alternating trial order. Every output career matched the first result byte for byte within its workload and season.

| Season | Workload | Trial pairs | Baseline median | Candidate median | Median paired change | 95% paired interval | Candidate faster |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | Scheduled week | 1 | 0.566 s | 0.527 s | -38.5 ms | — | 1/1 |
| 1 | Injury-only week | 1 | 1.242 s | 1.317 s | +75.0 ms | — | 0/1 |
| 1 | Six spring rounds | 1 | 2.299 s | 1.569 s | -730.4 ms | — | 1/1 |
| 30 | Scheduled week | 9 | 0.481 s | 0.474 s | -5.2 ms | [-57.4, +138.4] ms | 5/9 |
| 30 | Injury-only week | 9 | 1.729 s | 1.671 s | +50.3 ms | [-456.4, +178.6] ms | 4/9 |
| 30 | Six spring rounds | 9 | 7.095 s | 6.807 s | -340.5 ms | [-1116.3, +618.5] ms | 5/9 |

The intervals resample trial pairs from the one career checkpoint per workload. Season one is a single preflight.

At season 30 the six spring rounds were 340 ms faster at the paired median. Five of nine pairs were faster, and the interval includes both a speedup and a slowdown. The scheduled and injury-only checks also span both directions. The [42 focused cases](https://github.com/MPags02/sunday-personnel/actions/runs/47673869021/job/146159032035) passed, including both unchanged pressure references and the new exact funding and extension checks. Keep this candidate outside the Mac queue on the available timing evidence.
