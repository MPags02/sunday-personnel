# Deferred V9 league game archive conversion

The Apple Silicon test compared three alternating pairs at each of career ages one and 30, with a single matched checkpoint at each age.
Both writers reopened the same complete careers and kept the prior backup bytes. The candidate reused the exact V8 vault on the first and cached saves. An edited historical game forced a rebuild and its changes survived a fresh open.
[Completed Apple comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47997611022/job/147249916802)

## Career age 1

| Measurement | Released V8 median | Deferred V9 median | Paired median change |
| --- | ---: | ---: | ---: |
| Complete save bytes | 5,042,147 | 5,042,147 | +0 |
| Stored vault bytes | 1,099,596 | 1,099,596 | +0 |
| Read old checkpoint (s) | 0.735 | 0.624 | -0.112 |
| First save (s) | 0.478 | 0.384 | -0.089 |
| Reopen new checkpoint (s) | 0.718 | 0.576 | -0.164 |
| Read oldest league log (s) | 0.035 | 0.035 | -0.003 |
| Cached save (s) | 0.394 | 0.352 | -0.068 |
| Archive rebuild (s) | 0.437 | 0.478 | +0.047 |
| Indexed seasons | 0 | 1 | +1 |
| Rebuilt save bytes | 5,041,595 | 4,838,671 | -202,924 |

## Career age 30

| Measurement | Released V8 median | Deferred V9 median | Paired median change |
| --- | ---: | ---: | ---: |
| Complete save bytes | 64,408,331 | 64,408,331 | +0 |
| Stored vault bytes | 42,095,111 | 42,095,111 | +0 |
| Read old checkpoint (s) | 3.139 | 2.997 | -0.327 |
| First save (s) | 1.005 | 0.934 | -0.083 |
| Reopen new checkpoint (s) | 3.369 | 3.119 | -0.523 |
| Read oldest league log (s) | 0.047 | 0.039 | -0.007 |
| Cached save (s) | 1.117 | 0.845 | -0.191 |
| Archive rebuild (s) | 2.771 | 2.421 | -0.038 |
| Indexed seasons | 0 | 2 | +2 |
| Rebuilt save bytes | 64,408,397 | 63,991,689 | -416,708 |

At age 30, converting two completed seasons saved 416,708 bytes on the rebuilt save, about 0.65%. Routine saves retained the original archive size. Rebuild timing varied across the three age-30 pairs from 0.881 seconds faster to 0.279 seconds slower.
The test covers one necessary rebuild per checkpoint. It establishes bounded conversion and exact recovery. The cumulative storage effect over later season transitions has yet to be measured.

Artifact 16144481625 ZIP SHA-256

05e58e03d9372ec63d3eb548567fb20c514404f83ed49604d4ffd601b4c80bd1

The JSON file alongside this report contains all 12 measurements from the verified artifact.
