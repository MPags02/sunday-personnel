# When the interceptor loses the ball

Four fresh game careers produced 1,569 intercepted passes over 1,088 games. The ball was returned on 1,421 picks. In all 1,527 cases with a scoreless interception followed by another snap in the same period, the intercepting team owned that next snap. No interception recorded a fumble by the returner. The same games recorded 354 ordinary fumble events on other plays. [Per-season simulation results](four-current-weekly-leagues.json)

In the 2021–25 NFL regular seasons, the play-by-play credited 2,055 interceptions on plays other than conversion tries. On 29 of those plays, the interception and fumble were credited to the same player. The throwing club recovered eight, the intercepting club recovered 14, and seven went out of bounds with possession retained. Players from the original offense drew forced-fumble credit on 21. Three other plays contained a quarterback fumble and an interception, with different players credited. [Credited plays and totals](credited-2021-to-2025.json) · [Underlying play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

Minnesota receiver Jalen Nailor forced and recovered the ball after Riq Woolen intercepted a pass in their 2025 game against Seattle. In another case that season, Arizona center Hjalte Froholdt forced Coby Bryant’s fumble and Trey Benson recovered. Both plays kept the quarterback’s interception and the defender’s return in the gamebook. [NFL film of Nailor’s recovery](https://www.nfl.com/videos/two-turnovers-in-one-play-nailor-s-perfect-tackle-ceases-woolen-s-int-return-for-a-fumble-recovery)

The game needs the ball carrier, forcing player, recovering player and final possession from the same play. Scoring and return yardage must reconcile with the field spots. The observed rate is small. A future change should also preserve the far more common return that ends with a tackle or at the sideline.

## Replay

Run `python gamebooks.py DIRECTORY OUTPUT.json` against the five yearly compressed play-by-play CSVs. The observer includes credited interceptions on live penalty plays and also counts the subset without a penalty flag. The recovery follows the indexed fumbler and recovering team. A separate count records fumbles out of bounds with possession retained.

Link `games.swift` against the release-built, test-enabled PersonnelCore module from commit `ddf1cadfd1f2104d18c481c37b155d08aef85dd8`. Run the executable with seeds 311759, 853199, 631327 and 516067. Each league accepts its first actual appointment and advances through the regular season. The observer plays every week’s scheduled games against those clubs’ actual coach game plans. It varies the kickoff seed by fixture and keeps its observed games separate from the league’s weekly advance. The check compares the credited pass outcome with the next possession and also scans the play record for a fumble.
