# The ball at the defensive front

In 122 regular-season games from 2021, NFL tracking recorded 6,969 unpenalized passes with an identifiable passer, snap and release. The gamebook credited a player rushing on that snap with defending 130 passes. Eight became interceptions. On two of those, the gamebook credited two different rushers.

| Closest horizontal separation between ball and rusher | Tracked rusher-throws | Credited pass defenses |
| --- | ---: | ---: |
| Under 0.75 yd | 3,360 | 71 |
| 0.75–1.24 yd | 2,545 | 34 |
| 1.25–1.99 yd | 3,969 | 16 |
| 2–2.99 yd | 5,145 | 9 |
| 3–5.99 yd | 10,429 | 1 |
| 6 yd or more | 4,131 | 1 |

On Matt Ryan's interception against Tampa Bay, Vita Vea came within 0.02 horizontal yards of the initial ball flight, 3.29 yards behind scrimmage. His assigned blocker was 0.77 yards away at release. Shaq Barrett was 6.12 yards from that early trajectory, yet ultimately caught the deflection at Atlanta's 21. A.J. Epenesa has both batted a throw into his own hands and intercepted on a short route. Aidan Hutchinson's 20-yard return against the Giants came from a coverage drop. [Buffalo game account](https://www.buffalobills.com/news/bills-20-chiefs-17-final-score-game-highlights-stats-to-know) · [NFL account of Hutchinson's assignment](https://www.nfl.com/news/2022-nfl-season-week-11-what-we-learned-from-sunday-s-games)

The tracking calculation uses the gamebook's named players, PFF's actual pass-rush and blocking assignments and the football/athlete XY coordinates, interpolated between simultaneous frames in the first 0.4 seconds after release and within 3.5 yards of the line on the defensive side. It cannot measure the height of the ball or hands. The catch after an initial tip may take place outside the recorded flight. A credited pass defense on that play alone cannot identify every uncredited deflection.

Over five full 2021–25 regular seasons, the gamebooks credited a DE, DT or NT on 1,510 of 88,788 eligible throws. Front players intercepted 73. There were 110 credits for front players on plays intercepted by a different defender. Across individual seasons, the number of throws credited to at least one lineman was 297, 329, 322, 285 and 277. This second sample uses the position on the year's roster, excluding all OLBs; a few of its interceptions were made in coverage. [NFL tracking data](https://www.kaggle.com/competitions/nfl-big-data-bowl-2023/data) · [nflverse play-by-play and rosters](https://github.com/nflverse/nflverse-data/releases)

Use `python release_lanes.py <tracking-folder> <play-by-play-and-rosters-folder>` with pandas and NumPy. The tracking folder contains the combined PFF scouting file `scouting.csv.gz` and per-game `tracking_GAMEID.csv.gz` files from Weeks 1–8 of the NFL's 2023 Big Data Bowl. Pass `--games 2` for a small smoke test. Use `python nfl_front_seasons.py <play-by-play-and-rosters-folder>` for the five-season position counts. The JSON outputs include individual gamebook text and measured distances for reviewing every credited example.
