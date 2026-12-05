# Yards after deep catches

[Issue #385](https://github.com/MPags02/sunday-personnel/issues/385) tracks the yards gained after securing a deep pass. The paired replay uses public `6be19ece` and the isolated #354 safety-help patch on the same revision. Each arm runs six four-season careers. The observer records final gamebook completions and separately samples ordinary route runs within the play resolver. The resolver sample records the assigned marker's leverage, the first stop and the support safety's estimated distance to the stop.

The [2021–24 nflverse play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp) supplies the regular-season comparison. The script counts completed passes with recorded air yards, YAC and distance to goal. It also repeats the view with at least 10 yards left between the catch point and goal line. Individual season totals and compressed source hashes are in `nfl-2021-24.json`. One completion lacked at least one of the required fields.

| Air yards and remaining field | NFL catches | Mean YAC | At least 10 YAC |
| --- | ---: | ---: | ---: |
| 0–4 | 14,363 | 4.79 | 14.0% |
| 10–14 | 4,913 | 3.43 | 9.9% |
| 20–29 | 2,054 | 5.27 | 15.2% |
| 30+ | 948 | 6.59 | 22.5% |
| 30+ with at least 10 yards left | 686 | 8.42 | 31.0% |

[Hosted engine comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47475241958)
