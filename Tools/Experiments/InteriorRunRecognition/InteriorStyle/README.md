# Does the signed player's stored style affect his interior assignment?

Generate the four standard careers with `Tools/replay_interior_run_scouting.py`. Use `sign/matchup.json`, the unmodified opener of the club that acquired Colby Salazar. Build this folder's `main.swift` against the tested PersonnelCore library and pass that JSON as the first argument and the desired result filename as the second. The baseline hash is e3d1bcd.

Between his 2026 Fox River file and his 2027 Columbia Narrows file, Salazar retained his original three tendencies (vertical 0.9516, risk 0.6202, patience 0.0092). He had 23 pressures in 172 rushes in Fox River and 19 in 259 with Columbia. This observer fixes the other players, abilities, plans and 96 game seeds. It varies only those three stored numeric preferences between 0.05 and 0.95. As the team's DT2, Salazar had exactly the same complete game film in all 96 games. The same experiment on starting EDGE Jackson Fowler changed all 96. Both actually played in every paired game.

The comparison isolates normal interior work on these real rosters. It does not establish what would happen when a DT takes an emergency job at another position, or that every defender should receive a universal version of the QB’s three preferences. The current scout report grades different DT capabilities, while the coach and actual opponent still affect the assignment and result.

[Two possible interior playing styles and their tradeoffs](https://github.com/MPags02/sunday-personnel/issues/132)

## NFL runner direction

`python nfl_runner_reversals.py PARQUET_DIRECTORY` uses the NFL’s 2024 Big Data Bowl tracking from the first nine weeks of 2022. A qualifying running back covered at least 0.45 lateral yards in the 0.3 seconds after a marked handoff and had at least 0.6 seconds before first contact. The defender must be a DT/NT lined up on the other side of the ball within 1.5 lateral yards of a guard. This uses actual player positions. The dataset provides no assigned gap, preferred technique or charted wide-zone call.

Of 2,575 eligible plays, 115 backs reversed at least 0.75 lateral yards from their early path before first contact. Rates were 2/40 with the backside DT more than half a yard into the backfield at 0.5 seconds, 66/1,500 near the line and 47/1,035 on the defensive side. The depth split does not establish a relationship between shooting a gap and allowing a cutback. Testing a tendency needs the guard’s leverage on the actual defender, the runner’s choice and the eventual fit. [NFL description of the sample](https://www.nfl.com/news/nfl-announces-finalists-for-sixth-annual-big-data-bowl)
