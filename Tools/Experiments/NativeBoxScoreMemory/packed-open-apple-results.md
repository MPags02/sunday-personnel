# Packed V8 open phases on Apple Silicon

The archive workers overlap. Their elapsed times and process-wide memory readings cannot be added.

## 2 completed seasons

Plain open median 0.644 s and 65.56 MiB peak. Instrumentation median paired cost +54.0 ms.

1,877 decoded player records hold 3,419 rows and 6.96 MiB of inline row payload, excluding heap references, array capacity and allocator overhead. Filed careers 171. Archived books 60.

| Phase | Median elapsed | Median footprint at end |
| --- | ---: | ---: |
| decode | 679.7 ms | 65.42 MiB |
| envelope | 8.1 ms | 15.28 MiB |
| parallel-archives | 670.7 ms | 64.74 MiB |
| live-career | 509.3 ms | 64.77 MiB |
| season-vault | 189.7 ms | 45.81 MiB |
| retired-histories | 2.6 ms | 41.77 MiB |
| player-shard-0 | 146.0 ms | 25.49 MiB |
| player-shard-1 | 168.4 ms | 27.90 MiB |
| player-shard-2 | 145.0 ms | 26.36 MiB |
| player-shard-3 | 147.7 ms | 41.27 MiB |
| vault-restore | 0.9 ms | 65.42 MiB |
| live-validation | 0.1 ms | 65.42 MiB |

## 30 completed seasons

Plain open median 2.364 s and 427.29 MiB peak. Instrumentation median paired cost +144.7 ms.

1,871 decoded player records hold 11,630 rows and 23.69 MiB of inline row payload, excluding heap references, array capacity and allocator overhead. Filed careers 5,941. Archived books 900.

| Phase | Median elapsed | Median footprint at end |
| --- | ---: | ---: |
| decode | 2420.2 ms | 427.00 MiB |
| envelope | 41.2 ms | 124.83 MiB |
| parallel-archives | 2367.5 ms | 414.74 MiB |
| live-career | 958.8 ms | 382.49 MiB |
| season-vault | 1883.4 ms | 414.74 MiB |
| retired-histories | 257.5 ms | 341.84 MiB |
| player-shard-0 | 465.1 ms | 160.10 MiB |
| player-shard-1 | 441.9 ms | 159.14 MiB |
| player-shard-2 | 487.1 ms | 162.85 MiB |
| player-shard-3 | 414.3 ms | 270.70 MiB |
| vault-restore | 12.2 ms | 427.00 MiB |
| live-validation | 0.2 ms | 427.00 MiB |

## Interpretation

At 30 seasons, the season vault was the longest observed decode worker. Its median was 1.883 s within the 2.368 s parallel decode group. Measure the vault's stored fields individually before choosing an optimization. The inline player-row figure describes the rows themselves. The process peak includes the whole open.


## Reproduction

[Hosted run 48015674786](https://github.com/MPags02/sunday-personnel/actions/runs/48015674786/job/147304025429) ran [Experiment source](https://github.com/MPags02/sunday-personnel/commit/b397f28fc98ff77029e35fd39933944a58105eb9) against [Released engine 26b041c2](https://github.com/MPags02/sunday-personnel/commit/26b041c2f26ea7e7faf2d0eb7f3713ee159b0535). Artifact `16149863893` is 9,440 bytes with SHA-256 `1f511e6c744e8803ffe40531c747f1854630b849567eab803a178bc2c24be5ec`.

The reducer reproduced this summary from all 16 timing traces. The hosted job also checked equal complete next-week careers and byte-identical source backups. One generated career supplied both ages. The archived timing traces remained in GitHub Actions.

- Season 2 fixture SHA-256 `b5fae4ec274017623ec0fc704f4c037b9b87b00bfc6063bdd38cfa481fd1206b`.
- Season 30 fixture SHA-256 `213a32e865a82fab67e4ec41130e1dbbc7ff8c78a68f989e872e65c8bd1f8c60`.
