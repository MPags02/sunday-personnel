# Native retired-history codecs on matched V8 saves

Both writers passed the typed row and metadata checks. Each age uses one shared save and two alternating pairs.

| Career age | Players | Seasons | Frequency-ordered bytes | Single-pass bytes | Frequency median conversion | Single-pass median conversion | Paired change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 64 | 64 | 13,904 | 13,973 | 0.019 s | 0.007 s | -0.012 s |
| 30 | 5,870 | 44,732 | 6,280,733 | 6,342,595 | 8.860 s | 3.941 s | -4.919 s |

| Career age | Measurement | Frequency-ordered | Single-pass |
| ---: | --- | ---: | ---: |
| 1 | Compress section | 0.10 ms | 0.10 ms |
| 1 | Open index | 0.34 ms | 0.37 ms |
| 1 | Read 32 named players | 6.00 ms | 5.35 ms |
| 30 | Compress section | 46.71 ms | 27.08 ms |
| 30 | Open index | 98.06 ms | 45.78 ms |
| 30 | Read 32 named players | 43.70 ms | 47.83 ms |

## Release decision

The one-pass writer saved 4.919 seconds compared with the frequency writer on the matched season-30 archive. The isolated section occupied 6,342,595 bytes, 61,862 more than the frequency writer and 7,841,985 fewer than released V8 (55.29% smaller). Across the two single-pass processes, the median of the selected 32-player reads was 47.83 ms with the index and 25.38 ms through the existing V8 reader. Index opening and individual reads are different costs.

Keep this a codec experiment. It still takes about four seconds to convert the entire section on one season-30 save. Any production migration needs bounded conversion, a full-save measurement, and preserved archive reads. The deferred V9 and planned V10 release dependencies come first.

## Reproduction

The [hosted Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/48019328943/job/147316192209) ran the [native observer](https://github.com/MPags02/sunday-personnel/commit/3b2d008f837475b99a19aded8b16eae3b8c3b073) against [V8 engine d4230fb2](https://github.com/MPags02/sunday-personnel/commit/d4230fb2155427db5c4adf8c0647b856b1ce387a). All eight timing rows match the runner log, and the archived reducer reproduces this timing table byte for byte. Only compact timings and hashes are retained here.

- Artifact `16152031156`, 4,460 bytes, SHA-256 `636210fc4586db822c1dfdce48de52058546b743e6fa35087c5f5ffd05219c73`.
- Season 1 checkpoint SHA-256 `50ae2a3ade400e5a5199beca821a81aee0eff3e5d3a56385d2a4ba845d176c9d`.
- Season 30 checkpoint SHA-256 `6f145a52e2bfd0732da57d3f2ffacb6dcdcee1f403818e6bb7057a0bc77d9c0d`.
