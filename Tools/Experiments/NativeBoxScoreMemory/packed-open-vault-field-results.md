# Packed V8 season vault fields on Apple Silicon

The archive workers overlap. Their elapsed times and process-wide memory readings cannot be added.

## 2 completed seasons

Plain open median 0.728 s and 65.45 MiB peak. Instrumentation median paired cost -13.0 ms.

1,877 decoded player records hold 3,419 rows and 6.96 MiB of inline row payload, excluding heap references, array capacity and allocator overhead. Filed careers 171. Archived books 60.

| Phase | Median elapsed | Median footprint at end |
| --- | ---: | ---: |
| decode | 711.0 ms | 65.46 MiB |
| envelope | 5.8 ms | 15.28 MiB |
| parallel-archives | 703.8 ms | 64.81 MiB |
| live-career | 531.7 ms | 64.84 MiB |
| season-vault | 214.0 ms | 45.05 MiB |
| retired-histories | 3.0 ms | 41.88 MiB |
| player-shard-0 | 165.2 ms | 25.59 MiB |
| player-shard-1 | 172.3 ms | 26.89 MiB |
| player-shard-2 | 175.0 ms | 26.74 MiB |
| player-shard-3 | 162.0 ms | 41.39 MiB |
| vault-restore | 0.9 ms | 65.46 MiB |
| live-validation | 0.1 ms | 65.46 MiB |

The next table isolates sequential work inside the vault worker. The field measures are nested inside vault-decode.
Process memory readings include the other open workers.

| Vault phase | Median elapsed | Median process footprint at end |
| --- | ---: | ---: |
| vault-expand | 9.3 ms | 32.22 MiB |
| vault-decode | 201.3 ms | 45.05 MiB |
| vault-field-container | 0.0 ms | 32.54 MiB |
| vault-field-cutoff | 0.0 ms | 32.54 MiB |
| vault-field-film | 44.4 ms | 35.53 MiB |
| vault-field-filedFilm | 0.0 ms | 35.53 MiB |
| vault-field-playoffBooks | 5.1 ms | 36.21 MiB |
| vault-field-leagueGames | 2.1 ms | 36.86 MiB |
| vault-field-transactions | 0.0 ms | 36.86 MiB |
| vault-field-filedTransactions | 0.2 ms | 37.22 MiB |
| vault-field-injuries | 113.3 ms | 42.98 MiB |
| vault-field-filedMedical | 0.7 ms | 43.20 MiB |
| vault-field-retirees | 6.7 ms | 43.34 MiB |
| vault-field-draftClasses | 23.1 ms | 45.05 MiB |
| vault-validate-transactions | 1.9 ms | 45.05 MiB |
| vault-validate-medical | 0.3 ms | 45.05 MiB |
| vault-open-film | 0.0 ms | 45.05 MiB |

## 30 completed seasons

Plain open median 2.649 s and 427.14 MiB peak. Instrumentation median paired cost +191.9 ms.

1,871 decoded player records hold 11,630 rows and 23.69 MiB of inline row payload, excluding heap references, array capacity and allocator overhead. Filed careers 5,941. Archived books 900.

| Phase | Median elapsed | Median footprint at end |
| --- | ---: | ---: |
| decode | 2729.7 ms | 426.95 MiB |
| envelope | 51.1 ms | 124.83 MiB |
| parallel-archives | 2661.0 ms | 414.80 MiB |
| live-career | 1169.5 ms | 383.49 MiB |
| season-vault | 2008.8 ms | 414.84 MiB |
| retired-histories | 280.1 ms | 339.49 MiB |
| player-shard-0 | 547.5 ms | 160.86 MiB |
| player-shard-1 | 517.6 ms | 158.53 MiB |
| player-shard-2 | 615.8 ms | 164.52 MiB |
| player-shard-3 | 504.5 ms | 269.87 MiB |
| vault-restore | 13.7 ms | 426.95 MiB |
| live-validation | 0.2 ms | 426.95 MiB |

The next table isolates sequential work inside the vault worker. The field measures are nested inside vault-decode.
Process memory readings include the other open workers.

| Vault phase | Median elapsed | Median process footprint at end |
| --- | ---: | ---: |
| vault-expand | 157.0 ms | 243.20 MiB |
| vault-decode | 1731.9 ms | 414.84 MiB |
| vault-field-container | 0.0 ms | 248.66 MiB |
| vault-field-cutoff | 0.0 ms | 248.66 MiB |
| vault-field-film | 619.1 ms | 344.59 MiB |
| vault-field-filedFilm | 0.0 ms | 344.59 MiB |
| vault-field-playoffBooks | 81.8 ms | 353.43 MiB |
| vault-field-leagueGames | 39.7 ms | 364.28 MiB |
| vault-field-transactions | 0.0 ms | 364.28 MiB |
| vault-field-filedTransactions | 4.1 ms | 372.42 MiB |
| vault-field-injuries | 306.3 ms | 385.17 MiB |
| vault-field-filedMedical | 26.3 ms | 392.48 MiB |
| vault-field-retirees | 186.9 ms | 392.65 MiB |
| vault-field-draftClasses | 463.7 ms | 414.84 MiB |
| vault-validate-transactions | 42.5 ms | 414.84 MiB |
| vault-validate-medical | 33.5 ms | 414.84 MiB |
| vault-open-film | 0.0 ms | 414.84 MiB |

## What the 30-season vault spends time on

The three largest typed field reads were existing inline film (619.1 ms), draft files (463.7 ms) and inline injuries (306.3 ms). Together they account for a median 80.3% of the typed vault phase, computed separately in each traced run. That phase is one worker in the complete open, and the traced open adds overhead.

The earlier [key-play filing experiment](https://github.com/MPags02/sunday-personnel/blob/8362739a05958e733d1d4314459248476e7e4499/Tools/Experiments/NativeCareerArchive/inline-film-apple-results.md) measured a small memory saving with a larger save. Split the current film field into key-play decoding and box-book loading before choosing a change. The draft and injury totals should also be judged against selected-file reads and preservation of complete histories.

## Reproduction

[Hosted Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/48022732336/job/147327611240) used [observer 78ec895f](https://github.com/MPags02/sunday-personnel/commit/78ec895fcccff98e6e9007cc3d3b523a22a0938e) on [released V8](https://github.com/MPags02/sunday-personnel/commit/26b041c2f26ea7e7faf2d0eb7f3713ee159b0535). The archived reducer reproduces the full timing table from all 16 samples. The hosted job also verified equal complete next-week careers and exact source backups.

- Artifact 16152834738, 13,864 bytes, SHA-256 `2d17b479e88223ae48ae80805a28b03c91b9f0bc55c8cd6e23a8ed3f5d271e16`.
- Season 2 checkpoint SHA-256 `0359a66740a556d80ed6818e509a86a696ae670cd11584a83b8f44b3fa879043`.
- Season 30 checkpoint SHA-256 `8325f2da5c72f29dc284500787a7129200c7c90fd4393d9d4b224e2554f62124`.
