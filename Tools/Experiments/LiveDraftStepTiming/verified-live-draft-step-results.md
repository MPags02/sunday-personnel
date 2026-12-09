# Verified watched-draft timing on Apple Silicon

From one generated career at seasons 1 and 30, the benchmark reopened the same saved draft in both arms. It compared two alternating pairs at each age. The cache is the one measured at `738c162853d71761630c01ff965a9800832c09b1`. Both arms saved every pick and matched the pick order and the final career digest in every pair. [Apple job 147638124458](https://github.com/MPags02/sunday-personnel/actions/runs/48089449196/job/147638124458)

At season 30, the paired median improvement across 486 timed rival picks was 103.85 ms for simulation and 102.01 ms for simulation plus disk save. The median combined step fell from 690.43 ms to 581.36 ms. At season 1, the paired median combined improvement was 3.63 ms. These are hosted macOS engine and save timings. The simulator walkthrough exercises the user-facing app separately.

The compact artifact includes all eight step files and the original summary. The archive checksum was verified and the original reducer reproduced the summary byte for byte. A separate calculation matched every ordinary rival pick by slot and recomputed both combined paired medians. [Artifact 16231301964](https://github.com/MPags02/sunday-personnel/actions/runs/48089449196/artifacts/16231301964)

Archive SHA-256 `05580e10460f32e9cfe2c6656a087a530f1ac82efdc61efafa8f24a65fdda3cb`.

## Original measurements

Both arms advance the same saved draft one pick at a time and save each result.

| Career age | Pairs | Timed rival picks per draft | Measure | Cold median | Cached median | Paired change |
| ---: | ---: | ---: | --- | ---: | ---: | ---: |
| 1 | 2 | 215 | Engine only | 9.98 ms | 7.15 ms | -2.80 ms |
| 1 | 2 | 215 | Career save | 239.09 ms | 239.65 ms | -0.58 ms |
| 1 | 2 | 215 | Engine and save | 248.91 ms | 246.23 ms | -3.63 ms |
| 30 | 2 | 243 | Engine only | 116.33 ms | 11.25 ms | -103.85 ms |
| 30 | 2 | 243 | Career save | 578.81 ms | 567.82 ms | -2.65 ms |
| 30 | 2 | 243 | Engine and save | 690.43 ms | 581.36 ms | -102.01 ms |

The final selection still plays training camp and is included in the exact career checks. The table measures ordinary rival picks.
