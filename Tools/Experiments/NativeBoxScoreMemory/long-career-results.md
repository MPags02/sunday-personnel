# Box-score memory in 15- and 30-season careers (#443, #444)

The [Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/47656075326/job/146102659196) generated the same seed 64511 career through 15 and 30 completed seasons and opened each checkpoint in five alternating fresh-process pairs. The comparison changes only the allocation strategy for retained compressed box-score buffers. At each checkpoint both versions wrote byte-identical original box-score payloads, kept the previous primary save byte-for-byte as the backup, and reopened the same complete week-two career. [The earlier 315-box check](https://github.com/MPags02/sunday-personnel/blob/56cdc3d7ae1f877be1a20cf3fd576290feca7890/Tools/Experiments/NativeBoxScoreMemory/right-sized-box-results.md) also verified 15 targeted cases, including both unchanged pressure references.

| Completed seasons | Archived box scores | Baseline median post-open footprint | Packed median post-open footprint | Median paired change | Paired range |
| --- | ---: | ---: | ---: | ---: | ---: |
| 15 | 450 | 252.66 MiB | 245.20 MiB | −6.92 MiB | −8.34 to −6.31 MiB |
| 30 | 900 | 456.50 MiB | 440.21 MiB | −16.34 MiB | −17.22 to −14.88 MiB |

Peak footprint at open had the same values. The next-week advance and autosave were measured once per variant. The peak through that save fell from 336.58 to 328.10 MiB at 15 seasons and from 585.74 to 569.55 MiB at 30. The box archives occupied 15,008,661 and 30,115,894 bytes before packing and used 8,132,824 and 16,320,540 bytes for the packed payloads. Those payload sizes refer to in-memory storage. The archive wire bytes stay identical.

| Time measurement | 15 seasons | 30 seasons |
| --- | ---: | ---: |
| Cold open, median of five paired changes | +87 ms | −88 ms |
| Read three chosen boxes, median of five paired changes | −3.41 ms | +3.44 ms |
| First save | 2.086 / 2.224 s | 2.979 / 2.849 s |
| Repeat save | 0.489 / 0.544 s | 0.867 / 0.718 s |
| Advance one regular-season week | 0.610 / 0.629 s | 0.679 / 0.619 s |
| Autosave after that week | 0.826 / 0.743 s | 0.996 / 1.096 s |

The cold-open changes ranged from −0.41 to +0.19 seconds at 15 seasons and from −1.06 to +1.39 seconds at 30. The memory effect was consistent, and the two single autosaves moved in opposite directions. Use the saved-memory result for release review. Keep the product change behind the vault and cold-archive dependencies. [Candidate](https://github.com/MPags02/sunday-personnel/commit/f31a63ed3bfedb0b7eba50ebf8a2efda09a09a0f)
