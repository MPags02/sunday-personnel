# Opening memory for a long career

The experiment played seed 64511 for ten seasons and wrote a normal vault save using the [exact #442 review](https://github.com/MPags02/sunday-personnel/commit/873daf23961585075c42d4fe464437be82e1cb08). It opened the resulting file twice per case, with a fresh Linux process for each open. Reduced cases use throwaway copies of the same checkpoint. Memory comes from the Linux process working set. [Hosted experiment](https://github.com/MPags02/sunday-personnel/actions/runs/47528868190/job/145701393128) · [Measurements](open-results.json)

| Diagnostic case | Mean time to open | Resident after open | Peak resident |
| --- | ---: | ---: | ---: |
| Complete save | 3.54 s | 212.9 MiB | 216.7 MiB |
| Omit film and playoff books | 3.58 s | 183.5 MiB | 187.2 MiB |
| Omit league game logs | 3.61 s | 198.4 MiB | 202.1 MiB |
| Omit transactions | 3.52 s | 203.3 MiB | 207.0 MiB |
| Omit completed injury reports | 3.19 s | 199.9 MiB | 203.6 MiB |
| Omit retired-player and draft records | 3.37 s | 200.5 MiB | 204.4 MiB |
| Omit per-player season pages | 1.58 s | 135.9 MiB | 139.6 MiB |

The complete save was 37.5 MiB and had 18,544 player-season rows for 3,815 players. Players outside the current active roster, injured reserve, practice squad, waivers and free-agent pool accounted for 7,061 rows across 1,739 player IDs. Omitting all player-season pages lowered resident memory by 77.0 MiB and open time by 1.96 seconds. Omitting the game film and other playoff books lowered resident memory by 29.4 MiB, with open time about the same. The cases vary one component at a time and use Linux as an engine proxy. The measurements are unsuitable as iPhone timing estimates.

Player season pages are the largest measured opening cost. Retain the current personnel's statistics in memory for drafting and contracts, and profile an indexed representation for inactive player histories. Preserve full historical lines, old-save loading, exported saves and league records.
