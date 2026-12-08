# Filed inactive prospects in a complete career

The trial required equal complete careers, equal next-week outcomes, and byte-exact backups.

| Years | Filed prospects | Primary size change | Cold open change | Peak change | Retained change | Selected read change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 15 | 1,860 of 4,080 | -0.167 MB | -0.028 s | -6.06 MiB | -6.11 MiB | +0.072 ms |
| 30 | 5,929 of 8,160 | +0.318 MB | -0.415 s | -18.30 MiB | -18.35 MiB | +0.069 ms |

- Age 15 converted in 1.909 s. Its one paired warm save changed +0.202 s.
- Age 30 converted in 2.905 s. Its one paired warm save changed +0.041 s.

- Age 15 was faster in 2 of four cold-open pairs and used less peak memory in 4 of four.
- Age 30 was faster in 4 of four cold-open pairs and used less peak memory in 4 of four.

## Verification

[Apple Silicon comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48036776258/job/147384358079) compared V10 `5d63c451` and V11 `bc077596`. The native harness checked the complete career, archived scouting file, equivalent next-week outcome, and byte-identical backups. The wave used one seeded career captured at two ages. The migration time applies to a first rewrite, and each warm-save figure represents one comparison.

The [6,444-byte artifact](https://github.com/MPags02/sunday-personnel/actions/runs/48036776258/artifacts/16162207030) matches SHA-256 `c458a8b5be78ac6dacf2fe7d141b0cc40333f25d5b78be9cf791653919299368`. The archived reducer regenerates the timing table byte for byte from the two migration rows, 16 cold samples and four warm samples.

| Age | V10 checkpoint SHA-256 | V11 checkpoint SHA-256 |
| ---: | --- | --- |
| 15 | `86ffbe9c6c79366674ff88a11991cdd84f1248e59bb40232c9e1a388a2a4fd68` | `4907a848d4eb07022a667497849050026de7f11fc3cff955c58b6abc29aab754` |
| 30 | `68fee26ae56dad2955af9646588d337146b659d64314a4364536bc08ef16d966` | `1655a4dc81dc11739971dd259c071a9f2f5c9b69775dde6fc9377eda5e0398b7` |
