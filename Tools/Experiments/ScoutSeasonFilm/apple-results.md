# Shared season-film timing on Apple Silicon

The season-film reuse stayed out of the release queue. All resulting careers matched byte for byte. The season-30 median paired savings were 3.7 ms in a scheduled review and 4.2 ms in an injury-only week, much smaller than the spread across pairs. [Hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47691058652/job/146213396552)

The two builds loaded the same saves using CareerDisk and timed one `advanceWeek()` call. Trial order alternated. The season-1 runs were one-pair preflights. Both season-30 input saves used packed V8 and held 5,673 filed histories. The scheduled sample had 388 eligible free agents and the injury-only sample had 396. Neither sample had an eligible free agent with a filed history. The packed store files only retirees who are outside current personnel, and current personnel includes free agents. The timings therefore measure the reuse of active season data and its effect on these weeks. [Packed history reader](https://github.com/MPags02/sunday-personnel/blob/3aad6f6357fc26554743fa2e3911d6e03c832698/Sources/PersonnelCore/League/PlayerHistoryArchive.swift) · [Personnel lookup](https://github.com/MPags02/sunday-personnel/blob/3aad6f6357fc26554743fa2e3911d6e03c832698/Sources/PersonnelCore/League/LeagueHistory.swift)

| Career age and week | Baseline median seconds | Candidate median seconds | Paired median change, ms | Candidate faster |
| --- | ---: | ---: | ---: | ---: |
| 1 / scheduled, Week 5 | 0.302 | 0.312 | +9.7 | 0/1 |
| 1 / injury-only, Week 8 | 1.070 | 1.084 | +14.4 | 0/1 |
| 30 / scheduled, Week 5 | 0.431 | 0.456 | -3.7 | 5/9 |
| 30 / injury-only, Week 8 | 1.640 | 1.708 | -4.2 | 5/9 |

For each pair, the change is candidate time minus baseline time. Season-30 changes ranged from 234 ms faster to 106 ms slower for scheduled weeks and from 258 ms faster to 399 ms slower for injury-only weeks. All 29 focused cases passed on each save format, including the unchanged pressure references. The regression verifies the filed-player lookup approach separately. Keep the existing weekly scouting path for #445. [V2 focused tests](https://github.com/MPags02/sunday-personnel/actions/runs/47690558551/job/146211824253) · [V8 focused tests](https://github.com/MPags02/sunday-personnel/actions/runs/47690558551/job/146211824649)

| Season-30 pair | Scheduled baseline, s | Scheduled candidate, s | Injury-only baseline, s | Injury-only candidate, s |
| --- | ---: | ---: | ---: | ---: |
| 1 | 0.423445 | 0.525303 | 1.966878 | 1.708393 |
| 2 | 0.383258 | 0.374310 | 1.678001 | 1.757398 |
| 3 | 0.551768 | 0.483415 | 1.596156 | 1.545205 |
| 4 | 0.632253 | 0.398340 | 1.570697 | 1.969383 |
| 5 | 0.498086 | 0.460832 | 1.587860 | 1.651549 |
| 6 | 0.329260 | 0.434885 | 1.789537 | 1.785308 |
| 7 | 0.460146 | 0.456454 | 1.594823 | 1.506762 |
| 8 | 0.403126 | 0.463168 | 1.807600 | 1.844099 |
| 9 | 0.431111 | 0.449577 | 1.639872 | 1.592465 |
