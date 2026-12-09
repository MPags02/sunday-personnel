# Fourth and goal from the 3 or 4

Issue #595 found nine tries per hundred fourth-and-goal snaps from the 3 or 4 in six settled simulator seasons on 61fd5545. NFL clubs tried 38 of 127 from the same spots in the 2022–24 regular seasons. The ordinary one-score group excludes the final two minutes of each half and has fewer attempts.

| NFL regular season | All tries and snaps | Ordinary one-score tries and snaps |
| --- | ---: | ---: |
| 2022 | 12 / 39 | 6 / 24 |
| 2023 | 5 / 30 | 2 / 20 |
| 2024 | 21 / 58 | 10 / 32 |
| 2022–24 combined | 38 / 127 | 18 / 76 |
| 2025 comparison | 21 / 43 | 9 / 20 |

## Field position after a failed try

The first-and-10 estimate in 61fd5545 is close to the mean NFL model estimate at the two spots. The NFL averages are from first-and-10 snaps with a margin of at most eight points and more than two minutes left in either half. The sample excludes penalties, kneels and spikes.

| Receiving offense's starting spot | NFL first downs 2022–24 | Mean NFL EP | Game EP |
| --- | ---: | ---: | ---: |
| Own 3 | 44 | −0.124 | −0.164 |
| Own 4 | 45 | −0.080 | −0.112 |

The difference in expected points is under 0.05 at both spots. A failed try already has a small expected field-position benefit in the game. The current model adds a field-goal security premium when the kick is likely to score, and gives the same full premium when a successful offensive play would score immediately as when it would just earn a first down.

[Play-by-play data](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

## Candidate

The candidate discounts the kick premium by the estimated immediate touchdown chance on fourth-and-goal. It uses the existing conversion estimate and preserves the expected points from a successful play, the opponent's starting field position and the chase-clock adjustment. Fourth-and-1 and fourth-and-2 continue through the existing short-yardage decision. The existing long-yardage comparison uses the same premium on a play that can only extend the drive.

[Review f77c5bc9](https://github.com/MPags02/sunday-personnel/commit/f77c5bc9de)

The paired hosted run compares eight opening leagues per arm, checks the decision regression against the original behavior, requires the published pressure reference tests in both arms and repeats the first schedule in each arm. The opening-league comparison is separate from the issue's six-season settled baseline.

[Hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48349207856)

Run the reducer on downloaded annual gzip files and the two jobs' game ledgers.

```sh
python3 goal_line.py nfl play_by_play_{2022,2023,2024,2025}.csv.gz
python3 goal_line.py simulation control/games.jsonl candidate/games.jsonl
```
