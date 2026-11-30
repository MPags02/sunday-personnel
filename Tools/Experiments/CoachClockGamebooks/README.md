# Coach clock decisions

Run the standard-library script on the regular and postseason NFL play-by-play files from 2021 through 2025. The optional `--plays` flag prints the game and play ID behind every count. [nflverse play-by-play releases](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

```sh
python nfl_timeouts.py /path/to/play_by_play_2021.csv.gz /path/to/play_by_play_2022.csv.gz /path/to/play_by_play_2023.csv.gz /path/to/play_by_play_2024.csv.gz /path/to/play_by_play_2025.csv.gz
```

The study follows an inbounds run, completion or sack to the next legal snap. It excludes turnovers, penalties, reported injuries, scores and kneels on the preceding play. The punt and final field-goal comparisons require both teams to have at least one timeout and the next snap to be the specified kick. They count which team called the first intervening timeout.

| Situation | Recorded next action |
| --- | --- |
| One-score first half, third-down stop from 0:30–1:50, fourth-and-three or longer on the punting team's 45 or deeper | Receiving team called first 67 times, punting team once |
| Tied fourth quarter, third-down stop from 0:12–0:55, ensuing field goal from the opponent's 37 or closer | Defense called first three times |
| First half, 0:19–0:47, offense has no timeouts and retains possession inside the opponent's 27, without an intervening timeout or injury | 38 spikes, 15 passes, four immediate field-goal tries, two expired halves |

The last case includes plays that earned a first down. In the punt and field-goal rows, a third-down stop short of the line to gain is required. The yard line in each case is the spot **after** the inbounds play.

Comparable career gamebooks and Windows reproductions are recorded on [the halftime punt issue](https://github.com/MPags02/sunday-personnel/issues/59), [the halftime scoring opportunity issue](https://github.com/MPags02/sunday-personnel/issues/60) and [the late go-ahead kick issue](https://github.com/MPags02/sunday-personnel/issues/61).
