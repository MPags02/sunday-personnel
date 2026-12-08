# iPhone Simulator career memory by phase

The season-30 walkthrough peaked at **862.2 MiB RSS during launch and import**, versus **381.2 MiB** for that phase at season one. Its next-highest phase was advance and save at **779.7 MiB**. Simply relaunching to the shelf peaked near 306 MiB at season 30. Reopening the selected career then reached 700.1 MiB. The largest season-one sample was **427.1 MiB** during advance and save. [Hosted iPhone Simulator run](https://github.com/MPags02/sunday-personnel/actions/runs/47965456165)

The two routes use career seed 64511 and the same iPhone 17 Pro Simulator model on one hosted Apple Silicon runner. They use the packed V8-era engine from public 2193553c, plus the observer's test and sampling changes. Each route imports a generated checkpoint, opens film, advances and saves, relaunches to the shelf, reopens the save, and opens film again. [Observer](https://github.com/MPags02/sunday-personnel/commit/71f58d574c066db39981c85f5ac4d48d3882e2c6)

| Phase | Season 1 peak MiB | Season 30 peak MiB | Season 1 seconds | Season 30 seconds | Season 1 samples | Season 30 samples |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Launch and import | 381.2 | 862.2 | 9.276 | 14.014 | 19 | 43 |
| Film after import | 406.8 | 706.2 | 24.040 | 24.983 | 118 | 131 |
| Advance and save | 427.1 | 779.7 | 7.066 | 7.810 | 36 | 40 |
| Relaunch to the saved shelf | 311.1 | 305.6 | 4.764 | 4.450 | 22 | 18 |
| Reopen the saved career | 378.2 | 700.1 | 4.480 | 6.027 | 20 | 25 |
| Film after reopening | 412.5 | 629.5 | 24.395 | 25.148 | 125 | 139 |

The checks matched all six non-overlapping intervals to the same host uptime clock used for polling. Each route recorded one app process for import through advance and a different process for relaunch through reopened film. The full traces held 361 and 416 app samples. The ZIP matched SHA-256 `3bd550844862df886b321d5b86be618f9e3b907a36f596d12952d3b7d0d97bae`.

Each value is the largest observed process RSS during a single simulator walkthrough at that age. The test timings include UI waits, and the polling interval can miss brief peaks. A physical iPhone's memory footprint requires a device measurement. The confirmed-import cache change can be tested on these same phases once its release branch is eligible. These numbers establish the V8-era baseline.
