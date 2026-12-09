# Fourth-and-goal decisions after the opening season

The revised immediate-score comparison and the published game ran the same 4,352 regular-season fixtures per arm across four four-season careers. Both artifact ZIPs matched their reported SHA-256, and their enclosed game ledgers matched their own checksums. The comparison below uses the 3,264 games from career seasons two through four. League seed, career season and fixture ID match between arms.

| Situation | Published | Candidate | NFL 2022–24 |
| --- | ---: | ---: | ---: |
| Fourth and goal from the 3 or 4 | 63 / 593 (10.62%) | 167 / 606 (27.56%) | 38 / 127 (29.92%) |
| Ordinary one-score, 3 or 4 | 21 / 323 (6.50%) | 90 / 356 (25.28%) | 18 / 76 (23.68%) |
| Fourth and goal from the 5 to the 9 | 65 / 736 (8.83%) | 96 / 739 (12.99%) | 26 / 224 (11.61%) |
| Ordinary one-score, 5 to 9 | 5 / 391 (1.28%) | 28 / 416 (6.73%) | 5 / 118 (4.24%) |

The primary increase is 16.93 percentage points with a paired whole-career bootstrap interval of +12.94 to +21.13 across four paired careers. The overall 5–9 increase is 4.16 points [+2.05, +5.67]. Scoring rises by 0.243 points per club-game, from 21.683 to 21.926. The opening-league comparison had a smaller scoring change of −0.026 points per club-game. The broader settled-career decision counts follow the original NFL filtering rules.

[Career match and checksummed game ledgers](https://github.com/MPags02/sunday-personnel/actions/runs/48355376477) · [Published pressure and decision checks](https://github.com/MPags02/sunday-personnel/actions/runs/48352862842)

Reproduce the settled cut from the two extracted game ledgers.

```sh
python3 goal_line.py simulation control/games.jsonl immediate-touchdown/games.jsonl --first-age 2
```
