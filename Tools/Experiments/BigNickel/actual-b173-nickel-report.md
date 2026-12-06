# Nickel safety usage after the active Mac cap reserve candidate

The replay compares `229363b4`, the Mac candidate for b173 after the kick-range and pass-blocking batches stopped, with `23c1c6e8`, which adds the existing #421 patch. Each version ran the same 2,176 opening-season games across eight seeds. The observer checked eleven distinct defenders on counted plays, and verified the identities of the safety in the slot and the four regular starters on every big-nickel snap. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47600710149)

| Measure | b173 before #421 | b173 with #421 | NFL reference |
| --- | ---: | ---: | ---: |
| Third corner | 80.13% | 64.70% | 58.33% |
| Third safety | 12.55% | 29.65% | 28.47% |
| Two most-used corners, combined | 193.17% | 192.73% | — |
| Two most-used safeties, combined | 191.23% | 192.00% | — |
| Safety in slot against two tight ends | 0.00% | 40.54% | 34.11% |
| Safety in slot against three receivers | 0.00% | 23.35% | 16.15% |
| Sacks per dropback | 8.20% | 8.23% | — |
| Yards per designed run | 4.17 | 4.18 | — |
| Points per club-game | 20.37 | 20.12 | — |

Third-safety share rose from 12.58% to 29.64% in the matched cohort and from 12.53% to 29.66% in the held-out cohort. Third-corner share went from 80.17% to 65.12% and from 80.08% to 64.28%. The game's three-safety package remains more frequent than in the NFL lineup sample against both offensive groups. All 46 focused tests passed on the same candidate, including the unchanged tackle and unblocked pressure references. [Methods and NFL sample](https://github.com/MPags02/sunday-personnel/blob/5597442d0bc32fffecd54c5be9d52520e25ec6a3/Tools/Experiments/BigNickel/README.md) · [Focused checks](https://github.com/MPags02/sunday-personnel/actions/runs/47600710149/job/145928034373)
