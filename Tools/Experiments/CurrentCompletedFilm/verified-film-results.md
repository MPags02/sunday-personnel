# Completed-film playback on current saves

The native checks require identical full careers and next-week careers and byte-exact recovery copies.

| Age | Metric | Control median | Filed median | Paired median change | Filed improved |
| ---: | --- | ---: | ---: | ---: | ---: |
| 15 | Cold open | 1.826 s | 1.689 s | -0.137 s | 4/4 |
| 15 | Selected repeat playback | 0.004 ms | 0.357 ms | +0.353 ms | 0/4 |
| 15 | Retained footprint | 241.510 MiB | 237.010 MiB | -4.578 MiB | 4/4 |
| 15 | Peak footprint | 241.510 MiB | 237.010 MiB | -4.578 MiB | 4/4 |
| 15 | Primary save | 33.261 MB | 33.042 MB | -0.218 MB | 4/4 |
| 30 | Cold open | 2.574 s | 2.148 s | -0.376 s | 4/4 |
| 30 | Selected repeat playback | 0.009 ms | 0.965 ms | +0.956 ms | 0/4 |
| 30 | Retained footprint | 428.307 MiB | 421.135 MiB | -7.375 MiB | 4/4 |
| 30 | Peak footprint | 428.307 MiB | 421.135 MiB | -7.375 MiB | 4/4 |
| 30 | Primary save | 64.396 MB | 64.395 MB | -0.001 MB | 4/4 |

- Age 15 migrated in 1597.7 ms. Its single matched warm save changed -0.136 s.
- Age 30 migrated in 2381.9 ms. Its single matched warm save changed -0.062 s.

## Verification

[Apple Silicon comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48040988317/job/147398426781) compared the inline and filed modes of `1352efdb` on the same seeded career at ages 15 and 30. The job reconciled the full opened and next-week careers, the selected game playback and the exact original backups. Film filing saved on all four cold opens at each age. The warm comparison has one sample per age.

The [6,878-byte upload](https://github.com/MPags02/sunday-personnel/actions/runs/48040988317/artifacts/16163095151) matches SHA-256 `834ddfb21ef3d30bb8a6043a04dc42de379f75cce05a27dd9e8346671d7d17d3`. The pinned reducer regenerates the entire timing summary byte for byte from 16 cold samples, two migrations and four warm samples.

| Age | Inline checkpoint SHA-256 | Filed checkpoint SHA-256 |
| ---: | --- | --- |
| 15 | `8719cde6d1a614a1f7bd970fbd013bca9d370ece60caba93c3d36a023e6553c6` | `63b1cbabb3c4295aa0fd6529fd6cc0540be3a0845b794cb943770ff8afb7bdf5` |
| 30 | `d76cb09e841edc8092a519f7acb6dde29bdb9779748f6b4498c2274f1b727d2e` | `120f3b5440b9a82b82534bf31f5b707c72b16c7e29d3b2aac4ed2bd8b7bc67a9` |
