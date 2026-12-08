# First-save cost of the indexed league-game archive

On the season-30 checkpoint, the direct count reader shortened the V9 first save by **2.115 seconds** in the paired trials. Median count decoding fell from **4.742** to **1.204 seconds** across 8,160 games. The resulting complete save was about **6.25 MB smaller** than released V8. That first save still took **5.703 seconds** with the direct V9 reader, versus **0.816 seconds** on V8. [Apple Silicon profiler](https://github.com/MPags02/sunday-personnel/actions/runs/47964102993)

At season one the paired first-save difference between direct and typed V9 was **-0.242 seconds**. Both V9 variants produced identical indexed pages at both ages and reopened equal careers. The direct reader had zero fallbacks. The profiler uses the same original checkpoint for all three arms at each age. It rotates writer order across three trials on the same runner per age. [Instrumentation](https://github.com/MPags02/sunday-personnel/commit/de939cc0a8725dd2fca772d4d3cfd268dc34821f)

| Season | Measure | Released V8 | Typed V9 | Direct V9 |
| ---: | --- | ---: | ---: | ---: |
| 1 | Complete save bytes | 5,059,673 | 4,856,280 | 4,856,280 |
| 1 | Stored vault bytes | 1,100,282 | 896,889 | 896,889 |
| 1 | Read old checkpoint (s) | 0.681 | 0.670 | 0.647 |
| 1 | First save (s) | 0.390 | 0.811 | 0.585 |
| 1 | Reopen new checkpoint (s) | 0.600 | 0.796 | 0.658 |
| 1 | Read oldest league log (s) | 0.032 | 0.038 | 0.031 |
| 1 | Cached save (s) | 0.360 | 0.495 | 0.374 |
| 30 | Complete save bytes | 64,218,452 | 57,965,475 | 57,965,475 |
| 30 | Stored vault bytes | 41,943,115 | 35,690,138 | 35,690,138 |
| 30 | Read old checkpoint (s) | 2.782 | 2.948 | 2.881 |
| 30 | First save (s) | 0.816 | 8.626 | 5.703 |
| 30 | Reopen new checkpoint (s) | 2.844 | 2.653 | 2.616 |
| 30 | Read oldest league log (s) | 0.037 | 0.028 | 0.027 |
| 30 | Cached save (s) | 0.875 | 0.957 | 1.090 |

| Tracked phase, seconds | Season 1 typed | Season 1 direct | Season 30 typed | Season 30 direct |
| --- | ---: | ---: | ---: | ---: |
| openSeasonPage | 0.031 | 0.033 | 0.957 | 0.979 |
| decodeCountPlists | 0.208 | 0.052 | 4.742 | 1.204 |
| indexStatNames | 0.001 | 0.001 | 0.012 | 0.032 |
| writeCountStreams | 0.012 | 0.017 | 0.356 | 0.436 |
| encodeIndexedSeason | 0.012 | 0.012 | 0.302 | 0.338 |
| packIndexedSeason | 0.002 | 0.002 | 0.045 | 0.046 |
| encodeOuterVault | 0.042 | 0.042 | 1.139 | 1.497 |
| packOuterVault | 0.003 | 0.004 | 0.109 | 0.133 |

The full save includes uninstrumented work. Individual phase medians come from separate samples and may differ from the median of their sum. Keep V9 staged pending the separate check of the exact shipping reader and its first-save behavior. [Exact product benchmark](https://github.com/MPags02/sunday-personnel/actions/runs/47972349461)

| Season | Original checkpoint SHA-256 | Hosted artifact SHA-256 |
| ---: | --- | --- |
| 1 | `68646adab2e2125cc7799df070f49d188ed5f19db05a71b0bd0e40552140406f` | `20411b0db221ce1a93b38ddba71ee550e79b55fa327778ca149c63115c82e92a` |
| 30 | `ab83d20d3f295503cadace36c188c921159c049cc2e34bcb2749b40577c83252` | `f0a0cb6359ed57755043464cfd616e72ce7338244c99cacadf4b86e4a217de4b` |
