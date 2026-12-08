# Deferred V9 on four consecutive season transitions

Both writers started from the same 30-season V8 checkpoint and advanced through ordinary game play.
All four pairs reopened the same complete careers and archived games. Correlated timing comes from one career per arm.

| Career age | Newly indexed seasons | Total indexed seasons | V8 save bytes | Deferred save bytes | Rollover delta (s) | Following autosave delta (s) |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 31 | 2 | 2 | 66,450,923 | 66,036,604 | -0.256 | -0.202 |
| 32 | 2 | 4 | 68,467,714 | 67,640,940 | +0.091 | -0.169 |
| 33 | 2 | 6 | 70,476,987 | 69,240,195 | +0.162 | -0.014 |
| 34 | 2 | 8 | 72,535,779 | 70,885,151 | +0.861 | +0.286 |

The [Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/48010059778) verified the full reopened saves, prior backup bytes, archived games and previously indexed page bytes at every transition. Every following autosave reused its arm's rollover vault. By season 34 the deferred save was 1,650,628 bytes smaller (2.28%) and contained eight indexed seasons. The last rollover took 0.861 seconds longer and the following save took 0.286 seconds longer. These timings come from consecutive checkpoints on one matched career.

The writer is a lossless storage improvement. Its bounded conversion still adds a workload to season rollover, and total archive size grew over these four years.

- Starting checkpoint SHA-256 `7299abc5f953489f0d3fedbefa6e3e6878dc44ec3b6a5ecabaecf6d703c76ccb`
- Report artifact SHA-256 `1423b77bb2b9d93f0bfb29dc5333f1883c2720e5e1a761aad352bdb4b8c4e8ec`
