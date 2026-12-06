# Apple comparison of inline and on-demand film

[The Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/47607457495/job/145949228229) loaded the same 15- and 30-season careers with version 5 inline film and version 6 on-demand film. Each arm used three fresh processes per age. Both models reopened to equal career state, preserved exact recovery-copy bytes, and found three clips in the same archived game.

| Age | Metric | Version 5 | Version 6 |
| ---: | --- | ---: | ---: |
| 15 | Median fresh open | 2.18 s | 2.44 s |
| 15 | Retained memory after open | 172.13 MiB | 171.02 MiB |
| 15 | Peak memory through one week | 241.13 MiB | 236.38 MiB |
| 15 | Initial save | 33.36 MB | 33.56 MB |
| 15 | Warm save, one sample | 0.642 s | 0.541 s |
| 30 | Median fresh open | 3.96 s | 3.61 s |
| 30 | Retained memory after open | 292.31 MiB | 289.06 MiB |
| 30 | Peak memory through one week | 421.39 MiB | 417.67 MiB |
| 30 | Initial save | 63.91 MB | 64.29 MB |
| 30 | Warm save, one sample | 0.747 s | 0.856 s |

Opening the selected game’s clips took about 0.79 ms when filed and roughly 0.015 ms when already decoded. The measured aggregate memory gains were small, and open and save timings moved in different directions at the two ages. The transaction-year review therefore keeps the inline film writer, with version 6 readable for compatibility, and will measure the transaction change against the same version 5 base.
