# How far the offense has to go on third down

The featured teams converted 37.58% of 11,268 third downs in 408 games. NFL teams converted 39.69% of 6,874 third downs in 2024. Applying the NFL conversion rate for each distance to the game's mix of distances gives 38.31%. Part of the gap appears before the third-down call. The game creates fewer third-and-one situations and more third-and-seven through ten. [Distance and conversion counts](distance-and-conversions.json)

| Yards needed | Game share | NFL share | Game converted | NFL converted |
| --- | ---: | ---: | ---: | ---: |
| 1 or less | 7.6% | 11.8% | 68.7% | 69.5% |
| 2–3 | 15.9% | 17.0% | 57.0% | 52.2% |
| 4–6 | 26.7% | 25.0% | 45.3% | 44.8% |
| 7–10 | 31.6% | 27.0% | 29.0% | 32.2% |
| 11+ | 18.2% | 19.2% | 11.1% | 14.1% |

On fourth down the two overall conversion percentages were 56.82% in the game and 56.79% in the NFL. The game went for it 887 times across 408 featured fixtures, while NFL teams went for it 766 times across 272 fixtures. The situations in which coaches choose to try are part of that comparison. [Official NFL totals](https://www.nfl.com/stats/team-stats/offense/downs/2024/reg/all)

Compile `main.swift` against the public starting game's testing-enabled core at `d520db8` and pass a raw JSON output path. Run `python distance.py play_by_play_2024.csv.gz raw.json distance-and-conversions.json` using nflverse's completed 2024 play file. The counted NFL third and fourth downs each exactly reproduce the official NFL attempts and conversions. The simulation observer uses regulation and overtime scrimmage plays, includes scrambles and excludes kicks and penalties. Both sides of each featured fixture are included. [nflverse play-by-play releases](https://github.com/nflverse/nflverse-data/releases/tag/pbp)
