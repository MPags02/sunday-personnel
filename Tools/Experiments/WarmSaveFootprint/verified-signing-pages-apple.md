# Signing report pages on Apple Silicon

The same benchmark binary ran three pairs each on one season-one checkpoint and one season-30 checkpoint. The inline arm disables signing report filing. Every trial retained the full logical career, the exact previous checkpoint as its backup and the same signing report count in both arms. The report verifier checked all 12 measurements and reproduced the hosted summary byte for byte from artifact 16311583932, SHA-256 38c39f6e3e638b089046abf7e4b8ce2d9c910d084e9b93d44de241e541ee3d27.

| Measure | Season 1 median paired change | Season 30 median paired change |
| --- | ---: | ---: |
| Complete save size | 0 bytes | −162,215 bytes |
| Live payload size | 0 bytes | −508,467 bytes |
| Reopen time | +58.79 ms | −366.48 ms |
| Reopen peak memory | −0.05 MiB | −0.75 MiB |
| Warm save time | +127.11 ms | −220.57 ms |
| Warm save peak memory | +0.88 MiB | −4.72 MiB |

The season-30 candidate files 3,990 of 4,979 signing reports. The complete save shrinks by 0.24%, and peak memory on reopen falls by 0.18%. Warm save peak falls in all three mature pairs, with paired reductions of 4.19, 4.72 and 5.03 MiB from a 482.80 MiB inline median.

In the mature pairs, reopen and warm save are faster when the paged arm runs second and slower in the pair where it runs first. Reopen time deltas are −366.48, +230.28 and −560.45 ms. Warm save deltas are −220.57, +95.92 and −314.77 ms. The timing comparison has three pairs from one career and cannot separate that order effect from a durable speedup. The season-one candidate moves zero reports and writes exactly the same number of bytes.

Keep version 12 out of the release queue. The memory and size changes are small for another save format revision. The individual signing-report reads and lossless backup, transfer and corruption recovery remain verified as a prototype.

[Apple timing run](https://github.com/MPags02/sunday-personnel/actions/runs/48347677611/attempts/2) · [Core migration and recovery checks](https://github.com/MPags02/sunday-personnel/actions/runs/48346924008) · [Version 12 prototype](https://github.com/MPags02/sunday-personnel/commit/8799e3963f4c7e799f0d62f72b2d066fc831c374)
