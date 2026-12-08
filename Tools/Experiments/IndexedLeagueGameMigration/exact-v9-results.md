# Exact V9 first-save comparison

The eager V9 writer stays outside the release queue. At season 30, its first save took 5.616 s versus 0.889 s on V8. The complete file was 6,252,977 bytes smaller, and reopening took 2.992 s versus 3.114 s. The season-one first save also took longer.

The hosted Apple Silicon runner used the exact released V8 revision `d4230fb2` and V9 review `93e324b4`. It generated one checkpoint per age using the released engine and alternated three pairs. Every sample verified the complete reopened career, exact preceding backup bytes, the oldest league log and unchanged vault bytes on a cached save.

| Measurement | Season 1 V8 | Season 1 V9 | Season 30 V8 | Season 30 V9 |
| --- | ---: | ---: | ---: | ---: |
| Complete save bytes | 5,059,673 | 4,856,280 | 64,218,452 | 57,965,475 |
| Stored vault bytes | 1,100,282 | 896,889 | 41,943,115 | 35,690,138 |
| Read original V8 (s) | 0.593 | 0.640 | 3.300 | 3.819 |
| First save (s) | 0.359 | 0.502 | 0.889 | 5.616 |
| Reopen (s) | 0.552 | 0.564 | 3.114 | 2.992 |
| Read oldest league log (s) | 0.030 | 0.032 | 0.036 | 0.039 |
| Cached save (s) | 0.352 | 0.360 | 1.033 | 0.994 |

The age-30 first-save medians differ by 4.727 s. The next candidate retains the existing V8 bytes on ordinary saves and files up to two season logs when the vault is already being rebuilt. Confirm mixed-format reads, recovery and the entire rebuild cost before release.

[Hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47972349461/job/147161342793)
