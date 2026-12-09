# Verified warm-save memory on Apple Silicon

The live career plist was the peak-memory phase in all twelve saves sampled by phase. The observed median peak was 93.39 MiB in season 1 and 502.69 MiB in season 30. In season 30 the observed save already entered at about 442 MiB. Archive preparation peaked around 452 MiB, then encoding the live career reached about 503 MiB.

Hold the separate autorelease pools. The three paired season-30 comparisons changed peak footprint by +0.20 MiB at the median and save time by −55.25 ms. Individual timing changes ranged from −55.25 ms to +618.74 ms. Season 1 peak changed by +0.39 MiB at the paired median. Follow-up measurement should identify which fields still make up the live career after the season archive has been separated.

The probe used the released V8 writer at `d4bd4074` and an instrumented scratch copy. A single generated career supplied the season 1 and 30 checkpoints. The 18 saves each reopened as the exact advanced career and preserved the exact prior primary bytes as the recovery copy. The whole-save control, phase sampler, and phase sampler with nested pools each ran three times per age in rotating order. These are hosted macOS process footprints.

The 18 JSON files reproduced the hosted tables byte for byte after verification against artifact SHA-256 `6e686d3c3707948d9b2dd42da0d313dc341b439f4d3ef982ed2df856f648b64d`. [Observer](https://github.com/MPags02/sunday-personnel/commit/d0a27140b1d06d0da854461ce7b4daa2882f86ab) · [Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/48118125242)

## Warm-save footprint by phase

Plain samples the whole warm save, observed adds phase boundaries, and pooled also drains a short autorelease pool after each existing plist encode.

### Season 1

Prior bytes 5,061,577, format 8, distinct final file digests 9. Each restored career and preceding backup matches.

| Measure | Plain | Observed | Pooled | Paired pooled minus observed |
| --- | ---: | ---: | ---: | ---: |
| Peak footprint | 92.83 MiB | 93.39 MiB | 93.78 MiB | +0.39 MiB |
| Save time | 650.20 ms | 706.77 ms | 687.07 ms | -20.55 ms |

| Phase | Observed peak | Pooled peak | Paired change |
| --- | ---: | ---: | ---: |
| entry | 62.58 MiB | 61.55 MiB | -0.27 MiB |
| retiredHistory | 62.58 MiB | 61.55 MiB | -0.27 MiB |
| vaultSplit | 62.63 MiB | 61.61 MiB | -0.27 MiB |
| archivePages | 62.63 MiB | 61.61 MiB | -0.27 MiB |
| livePlist | 93.39 MiB | 93.78 MiB | +0.39 MiB |
| envelopePlist | 71.27 MiB | 71.17 MiB | -0.09 MiB |
| backup | 76.14 MiB | 76.05 MiB | -0.09 MiB |
| primaryWrite | 76.14 MiB | 76.05 MiB | -0.09 MiB |
| metadata | 76.14 MiB | 76.05 MiB | -0.11 MiB |

Largest sampled phase per observed pair: livePlist, livePlist, livePlist.

Largest sampled phase per pooled pair: livePlist, livePlist, livePlist.

### Season 30

Prior bytes 64,785,903, format 8, distinct final file digests 9. Each restored career and preceding backup matches.

| Measure | Plain | Observed | Pooled | Paired pooled minus observed |
| --- | ---: | ---: | ---: | ---: |
| Peak footprint | 502.92 MiB | 502.69 MiB | 503.07 MiB | +0.20 MiB |
| Save time | 1296.07 ms | 1300.31 ms | 1335.09 ms | -55.25 ms |

| Phase | Observed peak | Pooled peak | Paired change |
| --- | ---: | ---: | ---: |
| entry | 442.08 MiB | 441.89 MiB | -0.19 MiB |
| retiredHistory | 442.08 MiB | 441.89 MiB | -0.19 MiB |
| vaultSplit | 451.56 MiB | 451.33 MiB | -0.16 MiB |
| archivePages | 451.56 MiB | 451.33 MiB | -0.16 MiB |
| livePlist | 502.69 MiB | 503.07 MiB | +0.20 MiB |
| envelopePlist | 372.39 MiB | 372.67 MiB | +0.05 MiB |
| backup | 384.49 MiB | 384.77 MiB | +0.05 MiB |
| primaryWrite | 434.21 MiB | 434.49 MiB | +0.05 MiB |
| metadata | 434.21 MiB | 434.49 MiB | +0.05 MiB |

Largest sampled phase per observed pair: livePlist, livePlist, livePlist.

Largest sampled phase per pooled pair: livePlist, livePlist, livePlist.
