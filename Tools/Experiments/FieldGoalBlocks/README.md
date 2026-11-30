# Who gets credit for a blocked field goal?

Run the game sample from the repository root with a Swift toolchain.

```shell
swift run -c release --package-path Tools/Experiments/FieldGoalBlocks FieldGoalBlocks
```

The sample plays 272 complete matchups from the seed 84793 regular-season schedule. Each matchup starts with the opening roster for both clubs. It counts every attempt by distance, looks for a block in the film description and reconciles each kicker's makes and attempts with his game box. It excludes extra points.

For the comparison, download the 2021–25 regular-season play-by-play files in CSV.GZ format into a directory. The same files include postseason rows. The script selects regular-season field-goal attempts. A touchdown on a blocked attempt means the play resulted in a touchdown, regardless of which player recovered. [nflverse play-by-play releases](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

```shell
python Tools/Experiments/FieldGoalBlocks/nfl_field_goals.py path/to/data
```

The game recorded 858 makes and 165 misses, with no field-goal blocks. The five NFL seasons contained 101 blocked field goals in 5,352 attempts, eight on plays with a touchdown. The status of the ball depends in part on where it was touched and recovered relative to the line of scrimmage. [Simulation finding](https://github.com/MPags02/sunday-personnel/issues/79) · [NFL playing rules](https://operations.nfl.com/rules-officiating/2026-nfl-rulebook/)
