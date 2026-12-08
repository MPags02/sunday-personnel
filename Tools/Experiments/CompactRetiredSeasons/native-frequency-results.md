# Frequency-ordered retired-history index on Apple Silicon

[Hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/47968515747) checked every recorded retired-player season and original property-list value on exact V8 saves. The prototype stores a shared field table and a separate payload per player. It converts a complete retiree section in one operation.

| Career age | Players | Retired seasons | V8 section bytes | Indexed section bytes | Convert | Compress |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 64 | 64 | 30,018 | 13,904 | 0.012 s | 0.07 ms |
| 30 | 5,870 | 44,732 | 14,184,580 | 6,280,733 | 7.291 s | 25.85 ms |

| Career age | V8 section open | Indexed section open | V8 median read of 32 players | Indexed median read of 32 players | Paired read change |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 3.75 ms | 0.32 ms | 3.74 ms | 7.65 ms | +3.22 ms |
| 30 | 119.96 ms | 54.01 ms | 38.05 ms | 57.57 ms | +20.55 ms |

The season-30 section saved 7,903,847 bytes (55.72%). Its 7.29-second conversion would occur on the game’s save path if applied all at once. The indexed reader also reconstructs a property list for each player lookup. These observations measure the retiree section in isolation. The writer remains an experiment.

- Artifact SHA-256 `91eac8c77c03006d8f01f1036a163f52c0c7a19f91fc548e4e249a661c16bb5f`
- Season 1 checkpoint SHA-256 `d5a2b2a35ba18f90f55ad1630a3271f0c072ea5a8de10d4a0c89b20f9b8304cc`
- Season 30 checkpoint SHA-256 `c134f982b31ed57fcf716824c86ac515012fbc11ceb5292bc92ef4828f0e9e39`
