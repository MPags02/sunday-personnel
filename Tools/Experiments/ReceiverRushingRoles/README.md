# Receiver rushing assignments

The official boxes from 816 fully played games contained 38,027 attempts by listed running backs and 5,752 by quarterbacks, including kneels and scrambles. No wide receiver carried the ball. The three public-source league schedules use seeds 962003, 405793 and 1127017. [Simulator results](public-game.json)

| NFL season | Recorded WR rushes | Receivers with carries | Clubs with a WR carry | Rushing touchdowns |
| --- | ---: | ---: | ---: | ---: |
| 2021 | 433 | 104 | 32 | 22 |
| 2022 | 470 | 98 | 32 | 25 |
| 2023 | 464 | 97 | 31 | 23 |
| 2024 | 420 | 88 | 32 | 14 |
| 2025 | 367 | 81 | 31 | 12 |

These are officially credited rushing attempts by a rusher listed at WR on the same team's season roster. The play data do not establish the carrier's formation or the name of the play. Among receivers who ran at least once, the typical participant had two or three carries per season. Deebo Samuel had 59 carries for 365 yards and eight rushing touchdowns in 2021. Jayden Reed had 20 for 163 yards and a touchdown in 2024. [NFL play records](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [Season roster inputs](https://github.com/nflverse/nflverse-data/releases/tag/rosters) · [Samuel](https://www.nfl.com/players/deebo-samuel/stats/career) · [Reed](https://www.nfl.com/players/jayden-reed/stats/career)

The coach should be able to use a suitable, available receiver and the actual perimeter blockers. A sweep handoff, a forward tap pass and pure motion have different ball carriers, statistics and film. Any implementation needs to preserve the exchange timing, the threat of a handoff that the back keeps, and the edge defender's chance to follow or contain. The GM's depth-chart choice can make different players available.

Compile the standalone observer against the PersonnelCore release module from `8c7fd27`. Run it against the included seeds. The Python observer takes the five corresponding roster CSVs and compressed play-by-play CSVs, using only the standard library.

```sh
swift build --package-path ../../.. -c release
PRODUCTS=$(swift build --package-path ../../.. -c release --show-bin-path)
swiftc -O -I "$PRODUCTS/Modules" main.swift "$PRODUCTS"/PersonnelCore.build/*.o -o receiver-rushing
./receiver-rushing 962003 405793 1127017
python nfl.py /path/to/rosters-and-play-by-play
```
