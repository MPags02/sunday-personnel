# Complete career archive comparison on Apple Silicon (#443, #444)

At the 30-season checkpoint, the packed archive reduced the career file from 116.71 to 64.67 MB and the median open from 6.69 to 2.59 seconds. The measured peak footprint through the next autosave fell from 974.72 to 564.61 MiB. Raw box-score payloads, the prior save backup, and the complete career after the next week all passed equality checks.

The [Apple run](https://github.com/MPags02/sunday-personnel/actions/runs/47673380450/job/146157509908) generated one career with seed 64511 and measured the same checkpoints at ages 2, 15 and 30. V2 uses the released writer on the staged V3 engine. V3 uses the matched staged vault writer. V8 uses the [packed archive engine](https://github.com/MPags02/sunday-personnel/commit/f57883830f97b459850bba75a94e11e09ae71bac), which matches the [current storage review](https://github.com/MPags02/sunday-personnel/commit/81d939bee70eb88d831244aea14eaa518111808e) throughout PersonnelCore.

## File size and open

| Career age | Format | Checkpoint file, MB | Median cold open, s | Median footprint at open, MiB | Median selected box read, ms |
| ---: | --- | ---: | ---: | ---: | ---: |
| 2 | V2 | 9.90 | 0.925 | 71.87 | 21.48 |
| 2 | V3 | 9.77 | 0.850 | 72.97 | 21.99 |
| 2 | V8 | 7.12 | 0.873 | 65.78 | 24.89 |
| 15 | V2 | 59.73 | 4.144 | 314.03 | 20.63 |
| 15 | V3 | 59.90 | 3.741 | 324.92 | 20.56 |
| 15 | V8 | 33.53 | 2.159 | 244.76 | 22.07 |
| 30 | V2 | 116.71 | 6.690 | 586.66 | 18.90 |
| 30 | V3 | 116.93 | 6.445 | 610.53 | 19.67 |
| 30 | V8 | 64.67 | 2.592 | 438.33 | 18.95 |

Each cold-open value is the median of six fresh processes per format. The workload balanced format order across the six trials and read the same selected box in every arm.

## Next week and autosave

| Career age | Format | Next autosave, s | Peak through week, MiB | Peak through autosave, MiB | New primary, MB |
| ---: | --- | ---: | ---: | ---: | ---: |
| 2 | V2 | 0.650 | 89.36 | 137.55 | 11.34 |
| 2 | V3 | 0.709 | 90.11 | 123.77 | 11.22 |
| 2 | V8 | 0.564 | 81.28 | 113.38 | 8.57 |
| 15 | V2 | 2.694 | 380.55 | 537.00 | 61.20 |
| 15 | V3 | 1.277 | 391.96 | 531.69 | 61.34 |
| 15 | V8 | 0.702 | 285.75 | 334.53 | 34.97 |
| 30 | V2 | 4.838 | 708.38 | 974.72 | 118.19 |
| 30 | V3 | 0.982 | 731.77 | 986.02 | 118.38 |
| 30 | V8 | 0.928 | 508.39 | 564.61 | 66.12 |

Each row measures one next-week advance and autosave. The V8 first write at age 30 took 7.70 s, V2 took 7.46 s, and V3 took 6.36 s. Once each arm held a cached save page, the same-checkpoint repeat save took 0.75 s in V8, 3.35 s in V2 and 0.71 s in V3.

All three staged files advertised their expected version. Each next-week save preserved the preceding primary byte for byte as the backup, reopened to the complete in-memory career and matched the other formats after advancement. These measurements use a hosted Apple Silicon process. The native iPhone walkthrough and the actual V3 vault and archive-reader releases still govern the V8 rollout.

[Raw metrics](complete-archive-apple-results.json) retain the individual timings, sampled footprints, box payload counts and file sizes from the run.
