# What leaves third-and-one?

On second down with six to nine yards to go, a completed pass converted 64.6% of the time in 612 simulated games and 54.4% in 1,359 NFL games. The next snap was third-and-one after 7.4% of those game completions and 10.4% of the NFL completions. Short rushing plays also differed. On second-and-one through second-and-three, the offense converted 73.7% of designed runs in the game and 65.3% in the NFL. [Counts and individual seasons](second-down-outcomes.json)

| Where the pass was caught on second-and-6 through second-and-9 | Game catches | Game first down | NFL catches | NFL first down | Median yards after catch, game / NFL |
| --- | ---: | ---: | ---: | ---: | ---: |
| At or beyond the line to gain | 801 | 100.0% | 2,082 | 99.7% | 3 / 1 |
| One to three yards short | 469 | 63.8% | 1,507 | 49.8% | 3 / 2 |
| Four or more yards short | 1,158 | 39.1% | 3,699 | 30.8% | 5 / 5 |

Among catches one to three yards short, the receiver gained zero or fewer yards after the catch on 22.6% of game plays and 30.5% of NFL plays. Applying the NFL conversion rates to the game's number of catches in these three groups gives 57.2%, compared with the game's observed 64.0% for the same catches. That narrows the investigation to the receiver and tackler after arrival. Yards of separation, route, approach angle and defender's leverage can still differ within each group.

## Reproduce

Build `main.swift` against a testing-enabled copy of PersonnelCore from public main `e3d1bcd`. Each job plays a complete 17-game schedule, recording both teams. The first 24 jobs reproduce the scoring study. The following 12 use fresh seeds. In each set, the seed advances by 157 and the opening cycles through the three available clubs.

```text
second-down.exe 24 812471 original-jobs.json
second-down.exe 12 917323 new-jobs.json
python compare.py original-jobs.json new-jobs.json nfl-play-by-play-folder second-down-outcomes.json
```

The NFL input is the regular season from 2021 through 2025 in the nflverse play-by-play files. The comparison excludes turnovers, penalties on the measured play, and scrambles from designed runs. The catch-location split requires recorded air yards and a catch in the field of play or on the goal line. NFL completions with unspecified depth or a catch inside the end zone can still count in the overall completion denominator. NFL next-down counts use the next recorded snap with down and possession in the same half, skipping nullified plays. The game observer reads the immediate next event. The results include the separate number of plays where gain was exactly one yard short. For completed second-and-6 through second-and-9, those counts were 183 in the game and 804 in the NFL. [NFL play-by-play data and field dictionary](https://nflreadr.nflverse.com/reference/load_pbp.html)
