# Packing filed retiree histories in memory (#443)

The Apple Silicon comparison validated the same saved histories at ages 2, 15 and 30. Both readers wrote identical legacy retiree records and promoted the prior primary bytes to backup. Each pair also reopened equal complete careers after advancing Week 1. [Hosted Apple comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47676327417/job/146166911796)

## Fresh-process open and selected player reads

Five paired trials alternated order from the same checkpoint. Retained memory is the process footprint immediately after open. The sampled read covers three filed players.

| Seasons | Filed players | Retained MiB, original → packed | Paired retained change, MiB | Open seconds, original → packed | Paired open change, seconds | Three filed-player reads, ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 177 | 66.27 → 65.33 | -0.47 | 1.178 → 1.096 | -0.038 | 0.72 → 0.76 |
| 15 | 2,840 | 244.41 → 242.25 | -2.34 | 2.652 → 2.881 | +0.226 | 3.13 → 4.00 |
| 30 | 5,867 | 438.36 → 429.30 | -8.88 | 3.719 → 3.173 | -0.451 | 4.15 → 3.44 |

## Saving and recovery

Each checkpoint had one save sample per layout on each path. The first write and repeated write reused the same new writer. The next-week path resumed a fresh copy, advanced Week 1, saved and checked backup bytes.

| Seasons | Raw retired history bytes | First write, seconds | Repeat write, seconds | Next autosave, seconds | Peak through next autosave, MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 | 271,222 | 0.999 → 1.308 | 0.528 → 0.577 | 0.908 → 0.708 | 113.10 → 114.10 |
| 15 | 10,665,727 | 2.249 → 2.595 | 0.466 → 0.878 | 1.072 → 0.729 | 333.47 → 332.17 |
| 30 | 27,892,367 | 3.774 → 3.569 | 1.055 → 0.796 | 1.424 → 1.180 | 565.14 → 556.99 |

Season 30 used less memory in all five open pairs and had a lower peak in the measured next autosave. Season 15 had a slower open in four of five pairs and its single repeat write took longer. The save timings are one observation per layout and checkpoint.

The previously checked raw wire, portable decoder, legacy recovery and both pressure suites also passed. [41 focused cases](https://github.com/MPags02/sunday-personnel/actions/runs/47676327417/job/146166912090)
