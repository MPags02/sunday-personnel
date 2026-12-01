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
