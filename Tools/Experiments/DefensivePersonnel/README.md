# Defensive personnel replay

The Swift study plays the 272 scheduled regular-season fixtures from a newly accepted job. For each game it keeps the season-opening rosters, obtains each coordinator's normal opponent-specific plan, and runs the entire game. Defensive personnel counts include recorded regulation scrimmage results. The output separately counts excluded overtime snaps and emergency workers. Final points include overtime. The same season seed and fixture ID always produce the same replay seed.

With the project's Swift toolchain, run from the repository root on macOS or Linux.

```sh
swiftc -O -whole-module-optimization $(find Sources/PersonnelCore -name '*.swift') Tools/Experiments/DefensivePersonnel/main.swift -o defensive-personnel
for seed in 75210 75211 75212 75213 75214 75215 75216 75217; do
    ./defensive-personnel "$seed" "$seed.json"
done
```

In a Windows Swift developer PowerShell, use the equivalent commands.

```powershell
$core = (Get-ChildItem Sources/PersonnelCore -Recurse -Filter *.swift).FullName
swiftc -O -whole-module-optimization $core Tools/Experiments/DefensivePersonnel/main.swift -o defensive-personnel.exe
75210..75217 | ForEach-Object { .\defensive-personnel.exe $_ "$_.json" }
```

`nfl.py` accepts the play-by-play CSV.GZ and the participation CSV or Parquet for the same year. It selects regular-season regulation runs and passes, excludes spikes, kneels and conversion attempts, and requires 11 charted defenders. Standard 11 personnel has one back, one tight end and three receivers. Standard 12 has one back, two tight ends and two receivers. The output gives exact-five, six-or-more and four-or-fewer DB counts for each defense, package and season.

```sh
python -m pip install duckdb
python Tools/Experiments/DefensivePersonnel/nfl.py play_by_play_2024.csv.gz pbp_participation_2024.parquet > nfl-2024.json
```

NFL Next Gen Stats via nflverse supplies the 2022 participation data. FTN Data via nflverse supplies 2023 and 2024. See the [participation documentation and attribution](https://nflreadr.nflverse.com/reference/load_participation.html), [participation files](https://github.com/nflverse/nflverse-data/releases/tag/pbp_participation) and [play-by-play files](https://github.com/nflverse/nflverse-data/releases/tag/pbp).
