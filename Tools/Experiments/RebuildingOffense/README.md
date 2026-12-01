# Rebuilding offense and field position

Seed 96317 starts with a Mill Creek job offer. Use the Windows engine with this source. Each command creates or reads a private save. No player attributes or game results are edited.

```powershell
python Tools/replay_rebuilding_trades.py ENGINE.exe careers --seed 96317
python Tools/replay_rebuilding_offense.py ENGINE.exe careers/trade/opening-day.career veteran-drives
python Tools/replay_rebuilding_offense.py ENGINE.exe careers/keep/opening-day.career rookie-drives
python Tools/replay_rebuilding_offense.py ENGINE.exe careers/trade/opening-day.career promoted --promote "Cecil Mercer=OG2"
python Tools/replay_rebuilding_trades.py ENGINE.exe receivers --seed 96317 --bid "Carter Phillips=24100:46200" --bid "Laurence Monroe=8850:15700"
python Tools/replay_rebuilding_trades.py ENGINE.exe returning-line --seed 96317 --protect "Ahmad Nelson" --protect "Oliver Felton"
```

The weekly observer reads the complete featured game after each week and counts each possession which runs an offensive snap at or inside the opponent's 20. It records where the drive started, early-down yards, third downs, explosive gains and touchdowns. It checks that 17 different regular-season games were played.

For the controlled unit comparison, prepare the fixture with `python Tools/Experiments/RebuildingOffense/prepare.py careers/trade/opening-day.career opening.json`. Link `main.swift` against the release PersonnelCore library and its matching module, then pass `opening.json units.json` to the executable. It replays all 17 opponents eight times with the same random seeds and opening availability for each comparison. Lake City supplies the actual people from one position group at a time. Both teams employ wide zone. These fixed-availability games isolate positional changes. The ordinary Windows replays above include the calendar, injuries and live club decisions.

For the league comparison, pass the schedules file, the directory of five compressed play-by-play files named `play_by_play_2021.csv.gz` through `play_by_play_2025.csv.gz`, and an output JSON path to `nfl.py`. It uses regular-season games, counts the played 2021–25 schedule by club, and identifies possessions by game, drive and offense. Team scoring includes all points. An end-zone play starting outside the 20 can score without a red-zone snap. [NFL team standings](https://www.nfl.com/standings/league/2023/REG) · [Schedules](https://github.com/nflverse/nfldata/blob/master/data/games.csv) · [Play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

## Competing first-round receiving tight ends

Run `python Tools/Experiments/RebuildingOffense/prospects.py ENGINE.exe careers/market/on-clock.career tight-ends`. The replay files both scouts' reports before either selection, then spends #6 on one tight end per copy. It keeps #44 for OT Hugo Miller and promotes both rookies after camp.

| Candidate | Report after film and a workout | Rookie season | Club scoring |
| --- | --- | --- | --- |
| Nathan Tanner | 80–92, projects to finish outlet catches, 94 of 99 catchable college throws | 64 catches on 95 targets, 700 yards, 1 TD | 119 |
| Everett Briggs | 72–84, projects to separate underneath, 383 of 497 routes graded positively for speed | 65 catches on 92 targets, 719 yards, 1 TD | 104 |

Each had a four-year contract at $4.91M a year. Both clubs went 0–17. On reopening the two actual end-of-season saves, the subsequent Windows build with the receiving-role evidence change showed Tanner open in time on 73/112 charted reads with 9/12 outlets caught. Briggs was open on 68/102 reads and caught 9/14 outlets. The denominator covers the reads the game could chart. This comparison does not assign every difference in team scoring to its chosen player.
