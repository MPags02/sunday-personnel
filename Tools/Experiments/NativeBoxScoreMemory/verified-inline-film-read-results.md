# Inline archived film reads on Apple Silicon

The archive workers overlap. Their elapsed times and process-wide memory readings cannot be added.

## 2 completed seasons

Plain open median 0.709 s and 65.35 MiB peak. Instrumentation median paired cost +56.5 ms.

1,877 decoded player records hold 3,419 rows and 6.96 MiB of inline row payload, excluding heap references, array capacity and allocator overhead. Filed careers 171. Archived books 60.

| Phase | Median elapsed | Median footprint at end |
| --- | ---: | ---: |
| decode | 743.9 ms | 65.60 MiB |
| envelope | 8.5 ms | 15.33 MiB |
| parallel-archives | 738.1 ms | 64.95 MiB |
| live-career | 552.1 ms | 64.95 MiB |
| season-vault | 212.3 ms | 46.94 MiB |
| retired-histories | 3.3 ms | 42.27 MiB |
| player-shard-0 | 161.6 ms | 25.65 MiB |
| player-shard-1 | 177.8 ms | 27.52 MiB |
| player-shard-2 | 175.2 ms | 26.56 MiB |
| player-shard-3 | 162.4 ms | 41.72 MiB |
| vault-restore | 0.9 ms | 65.60 MiB |
| live-validation | 0.1 ms | 65.60 MiB |

The next table isolates sequential work inside the vault worker. The field measures are nested inside vault-decode.
Process memory readings include the other open workers.

| Vault phase | Median elapsed | Median process footprint at end |
| --- | ---: | ---: |
| vault-expand | 12.7 ms | 32.07 MiB |
| vault-decode | 200.4 ms | 46.02 MiB |
| vault-field-container | 0.0 ms | 32.38 MiB |
| vault-field-cutoff | 0.0 ms | 32.38 MiB |
| vault-field-film | 49.4 ms | 35.81 MiB |
| vault-field-filedFilm | 0.0 ms | 35.81 MiB |
| vault-field-playoffBooks | 4.7 ms | 36.60 MiB |
| vault-field-leagueGames | 2.2 ms | 37.26 MiB |
| vault-field-transactions | 0.0 ms | 37.26 MiB |
| vault-field-filedTransactions | 0.3 ms | 37.73 MiB |
| vault-field-injuries | 103.0 ms | 43.58 MiB |
| vault-field-filedMedical | 1.0 ms | 43.75 MiB |
| vault-field-retirees | 6.1 ms | 44.27 MiB |
| vault-field-draftClasses | 20.1 ms | 46.02 MiB |
| vault-validate-transactions | 1.9 ms | 46.93 MiB |
| vault-validate-medical | 0.3 ms | 46.94 MiB |
| vault-open-film | 0.0 ms | 46.94 MiB |

The film breakdown counts key-play reads and box books on the inline vault thread.
The remainder includes film headers, array decoding and timing overhead.

| Inline film work | Calls | Input units | Median time |
| --- | ---: | ---: | ---: |
| key-plays | 38 | 143 plays | 38.7 ms |
| box-bytes | 38 | 1,274,796 bytes | 0.2 ms |
| box-packing | 38 | 1,274,796 bytes | 3.0 ms |
| Remaining work | — | — | 7.6 ms |

## 30 completed seasons

Plain open median 2.619 s and 427.00 MiB peak. Instrumentation median paired cost +272.2 ms.

1,871 decoded player records hold 11,630 rows and 23.69 MiB of inline row payload, excluding heap references, array capacity and allocator overhead. Filed careers 5,941. Archived books 900.

| Phase | Median elapsed | Median footprint at end |
| --- | ---: | ---: |
| decode | 2752.7 ms | 427.06 MiB |
| envelope | 50.6 ms | 124.86 MiB |
| parallel-archives | 2686.5 ms | 414.94 MiB |
| live-career | 1074.5 ms | 382.29 MiB |
| season-vault | 2009.5 ms | 414.94 MiB |
| retired-histories | 254.4 ms | 340.44 MiB |
| player-shard-0 | 621.3 ms | 160.20 MiB |
| player-shard-1 | 603.1 ms | 159.31 MiB |
| player-shard-2 | 661.3 ms | 163.53 MiB |
| player-shard-3 | 511.2 ms | 269.39 MiB |
| vault-restore | 13.5 ms | 427.06 MiB |
| live-validation | 0.3 ms | 427.06 MiB |

The next table isolates sequential work inside the vault worker. The field measures are nested inside vault-decode.
Process memory readings include the other open workers.

| Vault phase | Median elapsed | Median process footprint at end |
| --- | ---: | ---: |
| vault-expand | 202.7 ms | 243.96 MiB |
| vault-decode | 1727.7 ms | 414.94 MiB |
| vault-field-container | 0.0 ms | 249.32 MiB |
| vault-field-cutoff | 0.0 ms | 249.32 MiB |
| vault-field-film | 566.9 ms | 345.27 MiB |
| vault-field-filedFilm | 0.0 ms | 345.27 MiB |
| vault-field-playoffBooks | 94.1 ms | 354.24 MiB |
| vault-field-leagueGames | 38.6 ms | 368.34 MiB |
| vault-field-transactions | 0.0 ms | 368.36 MiB |
| vault-field-filedTransactions | 6.5 ms | 379.92 MiB |
| vault-field-injuries | 271.6 ms | 385.06 MiB |
| vault-field-filedMedical | 30.0 ms | 392.40 MiB |
| vault-field-retirees | 212.1 ms | 392.48 MiB |
| vault-field-draftClasses | 459.9 ms | 414.94 MiB |
| vault-validate-transactions | 41.3 ms | 414.94 MiB |
| vault-validate-medical | 31.3 ms | 414.94 MiB |
| vault-open-film | 0.0 ms | 414.94 MiB |

The film breakdown counts key-play reads and box books on the inline vault thread.
The remainder includes film headers, array decoding and timing overhead.

| Inline film work | Calls | Input units | Median time |
| --- | ---: | ---: | ---: |
| key-plays | 542 | 1,963 plays | 423.8 ms |
| box-bytes | 542 | 18,511,718 bytes | 2.7 ms |
| box-packing | 542 | 18,511,718 bytes | 42.1 ms |
| Remaining work | — | — | 96.7 ms |

The [Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/48030612916/job/147354359073) compared exact released V8 with a scratch-only profiled build and verified complete careers after advancing a week and exact recovery copies. This report reproduces the uploaded summary from all 16 samples. The compact artifact SHA-256 is `7fd16f6fed5d689d0988759cbe03c21301e3b598f940789f6f938169384d8232`. The open timing comes from four process pairs per age.

On the mature checkpoint, archived key clips accounted for a median 74.6% of instrumented inline-film decode time. Reading the box bytes and packing them took 2.7 and 42.1 ms respectively at the median. The earlier [V5/V6 measured comparison](https://github.com/MPags02/sunday-personnel/blob/8362739a05958e733d1d4314459248476e7e4499/Tools/Experiments/NativeCareerArchive/inline-film-apple-results.md) found a modest cold-open win at age 30 and a loss at age 15. That layout remains held. A follow-up on the current save would need to preserve exact selected plays and establish a useful mature gain alongside selected-read latency, warmer saves and archive size.
