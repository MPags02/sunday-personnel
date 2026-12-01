# Starting field position after an ordinary kickoff

Twelve careers played their full regular seasons on the d520db8 football and roster rules. The experiment replayed each of the 3,264 fixtures with the same clubs, coaches, available players and game seed. An ordinary end-zone touchback placed the receiving offense at its 25, 30 or 35. The active career continued with its original game result each week. All original scores matched. A separate Windows save for seed 118307 reproduced all 272 matchups and both teams’ scores after reopening.

| End-zone touchback spot | All points per team game | Punts per team game | Starting yard after ordinary kicks | TD rate on matched opening touchbacks |
| --- | ---: | ---: | ---: | ---: |
| 25 | 19.82 | 4.76 | 25.11 | 19.5% |
| 30 | 20.29 | 4.65 | 28.48 | 21.1% |
| 35 | 20.89 | 4.58 | 31.83 | 24.0% |

Moving the touchback to the 30 added 0.48 points per team game (95% league-bootstrap interval 0.30–0.66). Moving it to the 35 added 1.08 (0.88–1.29). Among 2,177 opening touchbacks, the receiving offense snapped the ball at or inside the opponent’s 20 on 25.3%, 28.6% and 31.3% of drives. All 1,083 opening live returns with a subsequent series had identical starting spots, scoring, punts, scrimmage snap counts and red-zone access under all three treatments. The simulations cover 12 generated leagues. These intervals resample whole leagues to retain the connection between a team and its opponents.

The first scrimmage snap after an ordinary kickoff averaged the receiving 25.13 in 2023, 29.73 in 2024 and 30.80 in 2025 NFL play-by-play. In 2025 the 568 qualifying touchbacks ended at the 35 or 20, while 1,840 live returns led to a snap averaging 30.15. The game produced live returns averaging 25.33. Of its 30,021 baseline post-kick series, 67.2% followed a touchback, compared with 23.6% of 2,408 qualifying NFL series in 2025. Penalty kicks, declared onside kicks, safety kicks and kicks without a following offensive series are outside the NFL drive comparison. [2024 NFL kickoff rules](https://www.nfl.com/news/2024-nfl-season-explaining-rules-for-new-dynamic-kickoff) · [NFL Football Operations on permanent kickoff rules](https://operations.nfl.com/rules-officiating/featured-rules) · [nflverse play-by-play data](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

## Reproduction

Check out the study branch and run this from the repository root with Swift 6.4 and Python 3. The runner writes the individual fixture results to the specified directory and prints a summary.

```text
python -B Tools/Experiments/OrdinaryKickoffSpots/run.py path/to/results
```

Add `--seeds 118307 --windows-engine path/to/PersonnelEngine.exe` for the public Windows verification on the same revision. The Windows engine runs headlessly in a temporary saves directory. To check the official-season comparison, download the three nflverse CSV archives and run:

```text
python -B Tools/Experiments/OrdinaryKickoffSpots/nfl_drives.py play_by_play_2023.csv.gz play_by_play_2024.csv.gz play_by_play_2025.csv.gz
```

[Fixture and drive results](league-results.txt) · [NFL comparison](nfl-results.txt)

