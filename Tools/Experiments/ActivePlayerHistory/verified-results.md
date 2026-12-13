# Older active-player histories on Apple Silicon

These are isolated player-history shards from verified, unmodified version-8 saves.
The probe measures their four parallel reads, recent rows and historical lookups.
It does not measure whole-career open time or memory.

## 2 completed seasons

0 of 3,408 active rows across 0 players move to older pages. Those rows occupy 0.00 MiB of inline array elements before moving, excluding heap ownership.
1,863 complete player histories matched in order. Four checks covered an out-of-order import, an empty history and a missing player.
Encoded shards measure 0.827 MiB inline and 0.827 MiB split. The one-time split build took 0.225 seconds.

| Metric | Inline | Split | Paired delta |
| --- | ---: | ---: | ---: |
| Four shard decode (ms) | 203.628 | 204.287 | +1.313 |
| Resident increase from loaded bytes (MiB) | 12.930 | 12.945 | +0.016 |
| Process footprint after shard decode (MiB) | 16.282 | 16.290 | -0.000 |
| Process peak through shard decode (MiB) | 16.282 | 16.290 | -0.000 |
| Recent reads, 128 passes over sample (ms) | 0.097 | 0.098 | +0.001 |
| Complete history, four passes over sample (ms) | 0.004 | 0.005 | +0.001 |
| Full scan of all history rows (ms) | 0.072 | 0.075 | +0.003 |

## 30 completed seasons

8,774 of 12,288 active rows across 1,532 players move to older pages. Those rows occupy 17.87 MiB of inline array elements before moving, excluding heap ownership.
1,930 complete player histories matched in order. Four checks covered an out-of-order import, an empty history and a missing player.
Encoded shards measure 2.654 MiB inline and 3.997 MiB split. The one-time split build took 0.873 seconds.

| Metric | Inline | Split | Paired delta |
| --- | ---: | ---: | ---: |
| Four shard decode (ms) | 697.708 | 210.941 | -484.484 |
| Resident increase from loaded bytes (MiB) | 46.758 | 24.000 | -22.813 |
| Process footprint after shard decode (MiB) | 53.775 | 33.689 | -20.125 |
| Process peak through shard decode (MiB) | 53.775 | 33.689 | -20.125 |
| Recent reads, 128 passes over sample (ms) | 0.106 | 0.103 | -0.002 |
| Complete history, four passes over sample (ms) | 0.011 | 103.160 | +103.149 |
| Full scan of all history rows (ms) | 0.103 | 795.692 | +795.585 |

Each estimate uses six alternating pairs in isolated processes on each identical checkpoint.

## Decision

Keep the original V8 layout. The mature-career split saves 20.125 MiB of process footprint
after four isolated shard decodes and shortens the paired decode by 484.484 ms. It adds
1.343 MiB to the encoded shards. A complete active-history scan takes 795.585 ms longer
and four passes of the sampled player lookups take 103.149 ms longer. The recent-season
lookup is comparable. These results measure isolated active histories. They do not predict
iPhone process memory or whole-career open time.

The Mac queue's Settings and typography projection both use the same four active-history
shards. The pending saved-career transfer work does not change the active shard representation.
Season statistics, awards and the League Feed need historical scans, so the extra decode work
is relevant to ordinary use.

## Reproduction

- [Exact baseline](https://github.com/MPags02/sunday-personnel/commit/61fd5545e9c1e4979c49fef31066e425d17c666f)
- [Probe source](https://github.com/MPags02/sunday-personnel/commit/562f17b41c97f4406d66b3eb5490be25991346e9)
- [Successful Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/49096746092/job/151025405840)
- Artifact 16670007069, 10,196 bytes, SHA-256 `c5d17fe7bb9e47523226f40f9ce0329b5229b3c6eb3bafe25838775abdca2b86`
- 2-season fixture SHA-256 `39941cf777ebf0dd469396274b355c8e472fc43b7bf0e5444c63bf6fd1fbdf9d`
- 30-season fixture SHA-256 `c56d1762d3beee829ba66a76f4a1766f5c34c80d60f4840c6a8af824ea2ca418`

The committed reducer reproduced the archived summary byte for byte from all 24 measured runs.
