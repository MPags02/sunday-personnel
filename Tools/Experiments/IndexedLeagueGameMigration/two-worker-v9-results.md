# Two-worker V9 archive filing on Apple Silicon

Keep the eager writer outside the release queue. At season 30, two workers lowered the first-save median from 4.676 to 3.284 seconds and added 6.164 MiB in paired peak memory. This is a gain relative to serial V9. The separate exact V8 comparison measured a 0.889-second first save, so removing the automatic bulk migration remains the release path under test.

Each age used four alternating pairs on one generated V8 checkpoint. The candidate uses two workers only at eight or more unfiled seasons, so both age-one arms use serial filing. All indexed page hashes and saved careers matched within each age. The probe also checked the byte-exact preceding backup and reuse of the unchanged vault on a cached save.

## Season 1

| Measure | Serial median | Two-worker median | Paired change |
| --- | ---: | ---: | ---: |
| First save (s) | 0.599 | 0.607 | +0.051 |
| Peak RSS after resume (MiB) | 61.250 | 61.367 | -0.031 |
| Peak RSS through first save (MiB) | 92.031 | 91.203 | -0.922 |
| Cached save (s) | 0.442 | 0.422 | -0.036 |
| Complete save size (MiB) | 4.631 | 4.631 | +0.000 |

[Season 1 benchmark](https://github.com/MPags02/sunday-personnel/actions/runs/47988154311/job/147219783797)

## Season 30

| Measure | Serial median | Two-worker median | Paired change |
| --- | ---: | ---: | ---: |
| First save (s) | 4.676 | 3.284 | -1.273 |
| Peak RSS after resume (MiB) | 436.094 | 436.297 | +0.203 |
| Peak RSS through first save (MiB) | 626.414 | 632.625 | +6.164 |
| Cached save (s) | 0.802 | 0.894 | +0.032 |
| Complete save size (MiB) | 55.280 | 55.280 | +0.000 |

[Season 30 benchmark](https://github.com/MPags02/sunday-personnel/actions/runs/47988154311/job/147219783758)

All four season-30 pairs saved faster with two workers. The deferred writer indexes no more than two season logs during a rebuild and preserves the existing V8 archive on ordinary saves. The parallel experiment’s eight-page threshold is outside that path.

[Earlier exact V8 comparison](https://github.com/MPags02/sunday-personnel/blob/ce72559fe7f7b80e9599f895b7cf6355731ddb30/Tools/Experiments/IndexedLeagueGameMigration/exact-v9-results.md) · [Deferred rebuild test](https://github.com/MPags02/sunday-personnel/actions/runs/47997611022)
