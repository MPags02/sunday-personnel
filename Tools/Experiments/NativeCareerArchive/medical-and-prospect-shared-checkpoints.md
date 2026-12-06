# Medical history and prospect archives on Apple Silicon

The same career was saved and reopened at two, 15 and 30 seasons. Both layouts used those exact checkpoints. The measurements at 15 and 30 seasons used three fresh processes per layout in alternating order. [Hosted benchmark and complete logs](https://github.com/MPags02/sunday-personnel/actions/runs/47632936454/job/146029406438)

## Full career with filed retired-player medical history

Version 8 files closed medical history for inactive retirees and keeps those reports available on the player record. The full careers matched after opening, advancing a week, and reopening the new primary and prior backup.

| Seasons | Median cold open | Median retained footprint after open | Median peak at open | Primary file after advancing |
| ---: | ---: | ---: | ---: | ---: |
| 15 | 2.72 → 2.29 s | 171.88 → 170.74 MiB | 235.14 → 235.97 MiB | 34.44 → 34.82 MB |
| 30 | 4.41 → 3.38 s | 288.10 → 266.33 MiB | 409.74 → 402.80 MiB | 64.91 → 66.00 MB |

At 30 seasons, the filed layout saved about 1.03 seconds at open and 21.77 MiB of retained memory, with about 1.09 MB added to the primary save. A selected three-row medical history took 87.5 → 373.8 microseconds. The single 30-season warm-save sample was 2.39 → 0.97 seconds. Cold-open medians came from three runs. The warm-save measurement is a single observed pair.

## Prospect archive experiment

This comparison used the isolated season vault. Filing included only older prospects with neither current personnel membership nor a contract. Reopening reconstructed every draft file and the same remaining vault.

| Seasons | Older draft files / filed prospects | Median vault open | Median retained vault footprint | Vault size |
| ---: | ---: | ---: | ---: | ---: |
| 15 | 3,808 / 1,881 | 1.23 → 1.17 s | 56.56 → 57.17 MiB | 20.51 → 20.76 MB |
| 30 | 7,888 / 5,871 | 2.26 → 1.99 s | 111.67 → 110.14 MiB | 41.13 → 41.82 MB |

At 30 seasons, the isolated vault opened about 0.27 seconds faster and retained 1.53 MiB less memory, with a 0.68 MB larger vault. At 15 seasons the filed vault retained 0.61 MiB more. The medical archive has complete-career evidence and follows the version-7 release. Prospect paging remains a separate experiment pending evidence from the complete save and its readers.
