# Standalone box-score packing before the save vault (#443, #444)

The [Apple Silicon comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47664834579/job/146130327849) compares [released source](https://github.com/MPags02/sunday-personnel/commit/6b137cabf4bf5b67b2c3a55c119cdc7d0aaef557) with the [standalone packed-buffer candidate](https://github.com/MPags02/sunday-personnel/commit/fe85e9baf341c1683cce52118dbfe51ce00283f3). Both build with the same existing ranking annotations. They open one bundled older save and the same seed-64511 career at 15 and 30 completed seasons. The long-career measurements use five alternating fresh-process pairs. All three fixtures re-encoded to the original box-score bytes. At both long checkpoints, the backup matched the prior primary byte-for-byte and the complete next-week careers were equal.

| Completed seasons | Box scores | Baseline median memory after open | Packed median memory after open | Median paired change | Paired range |
| --- | ---: | ---: | ---: | ---: | ---: |
| 15 | 450 | 310.67 MiB | 301.05 MiB | −9.08 MiB | −9.70 to −8.78 MiB |
| 30 | 900 | 584.11 MiB | 565.44 MiB | −18.52 MiB | −19.34 to −17.95 MiB |

The initial 315-box fixture used 93.22 MiB after opening with raw buffers and 87.83 MiB with packed buffers. Each fresh open at both long checkpoints used less memory with the packed buffer. Peak footprint at open matched the retained readings for these trials.

| Measurement | 15 seasons, baseline → packed | 30 seasons, baseline → packed |
| --- | ---: | ---: |
| Median paired cold-open change | +57 ms | −35 ms |
| First save | 3.210 → 3.326 s | 7.752 → 9.920 s |
| Repeat save | 1.529 → 1.439 s | 3.052 → 4.224 s |
| Peak through the next week | 375.99 → 366.81 MiB | 703.38 → 685.71 MiB |
| Peak through the ensuing autosave | 531.52 → 530.83 MiB | 965.24 → 979.22 MiB |
| Ensuing autosave | 1.733 → 1.678 s | 3.137 → 3.332 s |

Each save or advance row is one observation per arm and age. Cold-open changes varied in both directions. The pre-vault encoder must expand the packed buffers to retain its original save representation. This run measures the total impact without isolating the transient allocation that drove the higher autosave peak.

The standalone release stays on hold. The [post-vault comparison](https://github.com/MPags02/sunday-personnel/blob/c3c4edbaa8c84eb8e1c89448747febd8b92d1efe/Tools/Experiments/NativeBoxScoreMemory/long-career-results.md) also preserved complete careers and wire bytes. It consistently reduced memory at open and took the observed 30-season autosave peak from 585.74 to 569.55 MiB. The two archive-dependent layout releases retain that measured candidate. [Focused pre-vault core tests](https://github.com/MPags02/sunday-personnel/actions/runs/47663625257/job/146126543688)
