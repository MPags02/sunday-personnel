# Archive size in a long career

The [hosted audit](https://github.com/MPags02/sunday-personnel/actions/runs/47531803522) played seed 64511 for 15 seasons with the existing #442 vault. At four checkpoints it encoded and decoded the completed-season vault and all four player-history pages. The decompressed bytes matched the original archive blocks. The live save stayed raw in the estimates below.

| Career season played | Original save | Raw LZ4 estimate | zlib level 1 estimate | zlib level 6 estimate |
| --- | ---: | ---: | ---: | ---: |
| 1 | 6.03 MB | 4.86 MB | 4.59 MB | 4.48 MB |
| 5 | 18.84 MB | 11.79 MB | 10.37 MB | 9.77 MB |
| 10 | 39.33 MB | 21.71 MB | 18.41 MB | 17.09 MB |
| 15 | 58.22 MB | 31.08 MB | 26.13 MB | 24.11 MB |

At season 15, raw LZ4 brought the estimated file from 58.2 MB to 31.1 MB, about 47% smaller. Encoding the vault and history pages took 0.12 seconds with the standard library on the hosted Linux runner, versus 0.57 seconds for zlib level 1 and 1.63 seconds for level 6. The Linux codec timings guide the choice of format. Apple timings and the combined save envelope are covered by separate verification.

The preview compresses completed archive blocks when they become smaller, keeps them reusable between saves, and retains the original records and gameplay. Its separate native and portable checks cover saved game and archive recovery.

[Raw measurements](results.json)
