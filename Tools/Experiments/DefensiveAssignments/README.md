# Which players take the snaps when the defense matches personnel?

This replay follows the third healthy corner and third healthy linebacker for both clubs, using opening rosters and the weekly coach plans. It plays the actual schedule and reconciles each individual game line against the snap record, including position work on scrimmage tries. For first-read targets it counts throws to the receiver assigned to that defender on the initial read. A second-read throw, an outlet, or a throwaway gives him no first-read target. First contact credits the first defender to reach the runner.

In the 75240 and 75241 leagues, 51 of 64 corners gained position snaps across the two matched schedules, with a median individual increase of 72.5. Fifty-five of 64 third linebackers lost snaps, with a median decrease of 58.5. Those linebackers had fewer first-read coverage assignments against three receivers (2,173 to 480) and more individual first contacts against two tight ends (212 to 256). The same players, coaches and opening rosters started each of the 544 matchups in both arms. Opponents can choose different plays as the games unfold. [Measured outcomes](../../../docs/playtests/third-corner-and-linebacker-assignments.json)

Save this directory outside the source checkout so the same observer can run against both commits. In a Swift developer PowerShell, run the following once from the baseline game checkout at `9cb771a`, then from `48c48d0` for the candidate. Use separate output directories.

```powershell
$study = (Resolve-Path $env:PERSONNEL_ASSIGNMENT_STUDY).Path
$core = (Get-ChildItem Sources/PersonnelCore -Recurse -Filter *.swift).FullName
swiftc -O -whole-module-optimization $core (Join-Path $study 'main.swift') -o assignments.exe
75240..75241 | ForEach-Object { .\assignments.exe $_ "$_.json" }
```

The NFL comparison joins one year of participation and play-by-play at a time. It selects regulation runs and passes, removes kneels, spikes and conversions, and requires eleven classified defensive players, a known down and yards to go. A short down has at most three yards to go. A late long down means third or fourth down with at least seven yards to go. A six-DB deployment and a seven-or-more deployment have separate counts. Use Python with DuckDB and the published files for each season. [nflverse play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [Participation](https://github.com/nflverse/nflverse-data/releases/tag/pbp_participation)

```sh
python nfl.py play_by_play_2024.csv.gz pbp_participation_2024.parquet
```

The four/five-DB trial can demonstrate substitutions and the resulting player work. A six-DB unit needs a sixth player and his actual assignment. [Dime personnel finding](https://github.com/MPags02/sunday-personnel/issues/92)
