# A defender's tackles for loss

The Windows replay takes Atlantic Reach through 2026–28. A second career promotes Carter Jackson from EDGE3 to EDGE1 on opening day. The coach uses those players as a run-defending front. Each command needs a fresh save directory.

```powershell
python -B Tools/Experiments/TacklesForLoss/replay.py <released-engine> <release-saves>
python -B Tools/Experiments/TacklesForLoss/replay.py <candidate-engine> <candidate-saves> --candidate
python -B Tools/Experiments/TacklesForLoss/replay.py <candidate-engine> <new-depth-saves> --candidate --promote-carter-jackson
```

The observer reads each play's final yards, possession, tackler and sack partners independently of the new individual totals. In 51 books it found 168 runs and 24 completed passes stopped behind the line by an identified defender. Twenty-five negative runs and two negative catches had no named finisher. All 51 scores and observed outcomes matched between the released and candidate games. The depth-chart variation supplied 51 additional gamebooks. All charted names and all three club-season totals in each career reconciled with their film.

| Carter Jackson in 2026 | Snaps | Pressures | Sacks | Runs stopped for loss |
| --- | ---: | ---: | ---: | ---: |
| Original depth chart | 190 | 4 | 1 | 0 |
| Promoted on opening day | 1,033 | 22 | 0 | 6 |

On reopening the 2028 save, Channel Bay’s Mason Gao led with 27 recorded loss tackles, comprising 17 runs and 10 sacks. His 17 game rows sum to 27. Week 16 against Redwood City accounts for three. Reopening the original 2028 save produced no loss leaders because those games predate the statistic.

## NFL comparison

The [NFL statistics guide](https://www.nflgsis.com/gsis/documentation/stadiumguides/guide_for_statisticians.pdf) distinguishes the primary tackler, an assisting defender and equal partners on a sack. Compare [Arizona–Tennessee](https://static.www.nfl.com/image/upload/v1677629436/gamecenter/c59f3fe3-b37c-11eb-a824-966776c37c34.pdf) for a run stopped with help, and [Houston–Indianapolis](https://static.www.nfl.com/image/upload/v1725883320/gamecenter/7d402acc-1312-11ef-afd1-646009f18b2e.pdf) for two players sharing a sack. The game's new stat uses recorded integer yards and the actual primary defender. No yardage loss means no loss credit. Fumbles whose only identified defender recovered the loose ball do not establish a tackler.

Run `python -B Tools/Experiments/TacklesForLoss/nfl_records.py <NFL-data-directory>` with nflverse `play_by_play_YYYY.csv.gz` and `roster_YYYY.csv` files for 2021–25. Across 7,616 negative rushes and completions with an individual loss credit, 7,612 credits matched the solo or primary tackler. The remaining four plays had fumbles, recoveries and a subsequent stop. None matched the first assist. None of 757 equal split sacks carried an individual loss credit. [Play-by-play files](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [Roster files](https://github.com/nflverse/nflverse-data/releases/tag/rosters)

## An open run-defense question

Build `field-study.swift` against PersonnelCore and run it with seeds 28501, 71318 and 843917. It plays 272 regular-season fixtures per opening roster, using that club’s game plan against each opponent. All three runs used the public football simulation at `8c7fd27`.

Of 2,720 named tackles for a loss on ordinary runs, linebackers made 131 (4.8%). In the NFL sample, players classified specifically as a Next Gen Stats middle linebacker accounted for 1,109 of 5,878 named, penalty-free, non-fumble designed rushing losses (18.9%). This conservative comparison excludes every outside linebacker from the NFL numerator. The sim uses listed positions. Neither roster classification establishes a player’s starting location on an individual play.

The chance for a linebacker to recognize an open gap and beat the climbing blocker is tracked separately in [issue 155](https://github.com/MPags02/sunday-personnel/issues/155). The aggregate stats and coverage comparison are in [results.json](results.json).
