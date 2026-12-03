# Fourth-down decisions

The observer runs the 272 regular-season fixtures for each opening league with the clubs' weekly plans. It seeds both versions from the same schedule and game state. The games play out independently after a call changes. The control revision is `7f38b721`.

Development uses simulator seeds starting at 61871 over four leagues and NFL play-by-play from 2022–23. The held-out comparison uses seeds starting at 65357 over six leagues and NFL play-by-play from 2024–25. League seeds increase by 157. Both reports count regulation fourth-down runs, passes, punts and kicks and omit penalties, spikes and kneels. They report attempts per team-game and attempt rates by yards to go, field position, score and clock. [nflverse play-by-play files](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

The first-down expected points in the development play-by-play informed the value of field position. The model weighs conversion and kick chances and the opponent's next starting spot. The late-game adjustment estimates the risk that a change of possession leaves too little time to mount the required scoring drives. Staff willingness moves the threshold on marginal calls. [NFL fourth-down decision guide](https://www.nfl.com/news/introducing-the-next-gen-stats-decision-guide-a-new-analytics-tool-for-fourth-do)

## Results

In development, tries per team-game went from 0.97 to 1.36 across 1,088 games. The 543 NFL games in that sample averaged 1.38. A repeat of the first baseline schedule with deterministic Swift hashing reproduced all 272 records.

The held-out comparison covers 1,632 simulator games and 544 NFL games. Percentages are the share of fourth-down opportunities in each situation.

| Situation | Control | Revised | NFL |
| --- | ---: | ---: | ---: |
| Tries per team-game | 0.94 | 1.32 | 1.48 |
| Fourth-and-1 | 67.09% | 68.50% | 73.71% |
| Fourth-and-2 | 37.78% | 38.96% | 43.30% |
| Fourth-and-3 to 5 | 7.15% | 18.15% | 24.52% |
| Fourth-and-6 to 10 | 3.64% | 9.03% | 9.32% |
| Opponent's 30 to 21 | 14.57% | 22.01% | 25.24% |
| Fourth quarter with 2–5 minutes left | 12.98% | 37.54% | 38.38% |
| Same window, trailing by 4–8 | 15.57% | 50.75% | 56.86% |
| Same window, trailing by 9+ | 15.15% | 70.81% | 71.53% |
| Final 2 minutes, trailing by 1–3 | 64.04% | 65.25% | 40.28% |

All six held-out schedules moved toward the NFL aggregate. The control schedules ranged from 0.91 to 1.00 attempts per team-game and the revised schedules ranged from 1.26 to 1.37. Scoring moved from 21.17 to 21.39 points per team-game. Among ordinary one-score situations with fourth-and-3 to 5, inside the opponent's 10 the revised game still tries less often than the NFL. The final two minutes retain their existing game-specific strategy.

## Reproduce

Set `study` to the absolute path of this directory. For each revision, use the following from its checkout and replace `comparison` with a unique path prefix. The release build must target the host so the observer can link its objects.

```sh
swift build -c release
study_build=$(swift build -c release --show-bin-path)
swiftc -O -I "$study_build/Modules" "$study/main.swift" \
    "$study_build"/PersonnelCore.build/*.swift.o -o /tmp/fourth-down-study
SWIFT_DETERMINISTIC_HASHING=1 /tmp/fourth-down-study 61871 4 > comparison-development.jsonl
SWIFT_DETERMINISTIC_HASHING=1 /tmp/fourth-down-study 65357 6 > comparison-held-out.jsonl
python3 "$study/compare.py" sim baseline-held-out.jsonl revised-held-out.jsonl > sim-held-out.json
python3 "$study/compare.py" nfl play_by_play_2024.csv.gz play_by_play_2025.csv.gz > nfl-held-out.json
```
