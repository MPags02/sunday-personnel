# Completed medical history on V10

Both layouts must preserve complete careers, selected medical files, exact quotes, next-week outcomes, and byte-exact backups.

| Age | Metric | Control median | Filed median | Paired median change | Filed improved |
| ---: | --- | ---: | ---: | ---: | ---: |
| 15 | Cold open | 1.946 s | 1.666 s | -0.264 s | 4/4 |
| 15 | Selected medical history | 0.010 ms | 0.120 ms | +0.110 ms | 0/4 |
| 15 | Club and agent quote pool | 9.740 ms | 23.234 ms | +14.031 ms | 0/4 |
| 15 | Retained footprint | 241.518 MiB | 239.557 MiB | -1.961 MiB | 4/4 |
| 15 | Peak footprint | 241.518 MiB | 239.557 MiB | -1.961 MiB | 4/4 |
| 15 | Primary size | 33.261 MB | 33.133 MB | -0.127 MB | 4/4 |
| 30 | Cold open | 2.878 s | 2.538 s | -0.402 s | 4/4 |
| 30 | Selected medical history | 0.011 ms | 0.104 ms | +0.094 ms | 0/4 |
| 30 | Club and agent quote pool | 15.722 ms | 26.878 ms | +11.156 ms | 0/4 |
| 30 | Retained footprint | 428.604 MiB | 425.010 MiB | -3.812 MiB | 4/4 |
| 30 | Peak footprint | 428.604 MiB | 425.010 MiB | -3.812 MiB | 4/4 |
| 30 | Primary size | 64.396 MB | 64.280 MB | -0.116 MB | 4/4 |

- After 15 seasons, migrating 1657 medical files took 1.668 s. The single matched warm save changed +107.7 ms. Both saves reused their existing vault.
- After 30 seasons, migrating 1648 medical files took 2.355 s. The single matched warm save changed -65.4 ms. Both saves reused their existing vault.
