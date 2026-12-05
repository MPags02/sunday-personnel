# Fourth-down decisions on the b166 candidate

[The completed replay](https://github.com/MPags02/sunday-personnel/actions/runs/47484896796) compared public `fb89b85b8f30fab00b47c0d07175c78bc2b88bc9`, the same engine with the #388 defensive calls at `6a82c1666e2370bd0e3c835eb650a1ae0f90a146`, and the active Mac candidate `689a4553f748f8bf2e0dd9e258c71fd619f91659` with #388 and #296. Each uses the original four development leagues and six held-out leagues. The first calendar repeated exactly in every arm. The report counts fourth-down runs, passes, punts and kicks in regulation and includes the official points credited to each club.

| Held-out measure | Public before b166 | #388 defense only | b166 with #296 | Archived NFL 2024–25 |
| --- | ---: | ---: | ---: | ---: |
| Tries per team-game | 0.93 | 0.94 | 1.27 | 1.48 |
| Fourth-and-1 | 66.65% | 67.45% | 69.06% | 73.71% |
| Fourth-and-2 | 39.57% | 39.02% | 39.64% | 43.30% |
| Fourth-and-3 to 5 | 7.66% | 8.34% | 19.39% | 24.52% |
| Fourth-and-6 to 10 | 4.06% | 4.00% | 8.77% | 9.32% |
| Opponent's 30 to 21 | 16.93% | 17.59% | 22.82% | 25.24% |
| Q4 with 2–5 minutes left | 14.15% | 15.08% | 41.75% | 38.38% |
| Q4 with 2–5 minutes left, trailing by 4–8 | 11.29% | 13.82% | 59.35% | 56.86% |
| Q4 with 2–5 minutes left, trailing by 9+ | 16.50% | 21.57% | 74.70% | 71.53% |
| Final 2 minutes, trailing by 1–3 | 65.74% | 58.02% | 62.59% | 40.28% |

Compared with the same defensive engine, the b166 strategy added 1,086 fourth-down attempts in 1,632 games. Short-yardage attempts changed by smaller amounts, and more of the additional tries came in longer-yardage and late trailing situations. At two to five minutes remaining, the revised aggregate was slightly above the NFL benchmark. Fourth-and-3 to 5 remains below the benchmark, and the late one-score comparison still shows more game attempts. Points per team-game in the held-out set rose from 21.68 with the defensive change alone to 22.11 with the combined release. The new attempt rate held above both earlier engines in all six held-out calendars.

[Reconciled development and held-out counts](b166-results.json) · [Original NFL benchmark and method](README.md)
