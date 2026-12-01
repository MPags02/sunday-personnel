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

## A coach-called jet handoff

The trial gives a moving receiver a real exchange, or lets the back keep the ball while the motion receiver takes the edge defender with him. The offensive coordinator chooses whether to install and call it. The available wideouts, lineups, fatigue and offensive scheme affect who gets the ball. On the handoff, an actual tackle works across the edge defender and another receiver tries to seal the force player. A linebacker and the safeties can beat the runner to his path, and a runner can escape an initial contact. Both blockers and their opponents appear in the optional snap chart. The gamebook counts a credited handoff as a rush and records the actual ball carrier on the fake. [Runtime and tests](https://github.com/MPags02/sunday-personnel/commit/57d0b80496bc3f74899cc8539ea9495b60f30e85)

Green Bay's film identifies the outside receiver's seal, the motion runner and the defender who lost leverage. In the NFL's 2022 tracking sample, 206 penalty-free WR handoffs had a recorded exchange. On 104, the runner was already moving at least three yards per second across the field around the snap. His median exchange came 0.8 seconds later and 3.35 yards behind the line. Cooper Kupp had seven of these handoffs and Chase Claypool had six. The motion threshold is a measurable proxy, and the sample covers nine weeks. [Packers game film](https://www.packers.com/news/what-you-might-ve-missed-the-power-of-subtle-influence) · [NFL Big Data Bowl 2024 tracking and definitions](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data) · [Tracking results](handoffs.json)

| Sample | Carries | Median yards | Yards/carry | Losses | Gains of 20+ | Gains of 40+ |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| NFL receiver crossing at the snap | 104 | 4 | 7.87 | 14 | 7 | 3 |
| Three calibration schedules | 694 | 4 | 7.07 | 76 | 43 | 22 |
| Five held-out schedules | 1,297 | 3 | 6.02 | 166 | 62 | 23 |

The earlier four-defender trial produced a one-yard median and an EDGE first contact on 372 of 658 charted hits. No inside linebacker could get there. In the held-out six-defender trial, there were 415 EDGE, 80 LB, 532 CB and 246 S first contacts. A sealed perimeter produced 8.35 yards per carry against 2.42 when the force player kept outside leverage. On the same original three 272-game schedules, total official carries went from 38,027 RB and 5,752 QB to 37,266 RB, 5,820 QB and 824 WR. The other two held-out schedules use new seeds. [Four-defender control](https://github.com/MPags02/sunday-personnel/commit/f7d2b2987faadb8534dcf9c1ab64ae9aa02f6ec0) · [Calibration](trained-schedules.json) · [Held-out outcomes and named film](held-out-schedules.json)

### Advancing careers and Windows games

Two ordinary leagues ran from 2026 through 2037 with weekly injuries, hires, personnel changes, draft classes and retirement. Across 24 seasons, 7,204 jet handoffs gained 43,420 yards and 351 touchdowns. Annual volume ranged from 183 to 355 (median 308), across 29–32 clubs. The median participating receiver carried twice. Another 33 carries went to listed wideouts on other assignments. A receiver can fill in for an unavailable back. All charted sweep totals reconciled between the regular-season box, individual season archive and club totals. [Seed 6026](career-6026.json) · [Seed 91837](career-91837.json)

Arjun Hansen had 22 carries for 122 yards plus 120 catches for Iron Harbor in 2030, and 146 jet carries through 2037. No leader in these 24 seasons reached Deebo Samuel's 59 official 2021 rushes across all of his NFL rushing roles. The dedicated backfield or hybrid receiver role and other WR runs remain open. [Hansen's career](career-91837.json) · [Samuel's official production](https://www.nfl.com/players/deebo-samuel/stats/career)

With Sun Valley, promoting Russell Hayes from WR4 to WR2 raised his year-end total from 22 catches on 28 targets and one 14-yard carry to 74 on 104 and three carries for two yards. Both season lines were visible on his depth card after reopening. In Atlantic Reach's max-protection offense, promoting Hassan Burgess from WR3 to WR1 earned him zero jet carries either way. Its opponent's film in Week 5 showed Zachary Reed's 21-yard touchdown at Q4 1:25, Mason Castillo sealing Colby Guzmán and Devin Thompson sealing Carter Jackson inside. The replay checks the contributing player film, game, club and archived regular-season stats. [Sun Valley WR4](sun-valley-wr4.json) · [Sun Valley WR2](sun-valley-wr2.json) · [Atlantic Reach WR3](atlantic-reach-wr3.json) · [Atlantic Reach WR1](atlantic-reach-wr1.json)

During the five held-out schedules there were eight lost sweep fumbles. The observer checks the actual recoverer and, when another snap follows in the same quarter, the receiving club and spot. Columbia Narrows' Benjamin Watson lost the ball to Parker Cook on a three-yard handoff in fixture 25 of seed 962003. The native regression reopens the game record and follows the next offense. Two prior 2028 Windows saves reopened with all 142 original plays and 1,639 season lines apiece and identical file hashes.

Run the tracking observer with DuckDB installed and the competition's tracking, plays, players and tackles CSV files. The three Swift observers build against the candidate module using the same compile command above, substituting the chosen source or product. A Windows replay requires the packaged engine and a fresh save folder.

```sh
python handoffs.py /path/to/2022-tracking
./sweep-calendar 28501 843917 71318 > calibration.json
./sweep-calendar 962003 405793 1127017 303881 678911 > held-out.json
python summary.py schedules held-out.json
./receiver-career 6026 12 > career.json
python summary.py career career.json
python gm_replay.py /path/to/PersonnelEngine.exe /tmp/atlantic
python gm_replay.py /path/to/PersonnelEngine.exe /tmp/atlantic-wr1 --promote
python gm_replay.py /path/to/PersonnelEngine.exe /tmp/sun-valley --years 1 --seed 1127017 --club 14 --rank 4 --promote
python legacy.py /path/to/PersonnelEngine.exe /path/to/old.career /tmp/legacy-copy
```

### Accepting an actual GM offer

The first two offers in a freshly generated league gave the GM different receiver rooms. The first club's Blake Vega began at WR4. He ran four times for six yards and caught 21 of 43 targets in year one. Moving him up to WR2 before kickoff gave him eight carries for 45 yards and 53 catches on 88 targets. The second club's Corey Griffin carried twice for two yards. The two-year runs kept the original staff in charge of calling handoffs and verified every recorded carry against game film. Each receiver’s archived season line was reopened after Week 18. [Film, chart positions and season lines](two-offers-and-a-depth-change.json)

Run the replay with seed 1127017, rank 4, two years and `--interview 1` or `--interview 2`. Add `--promote` to the first offer for the paired comparison. These careers used the receiver-handoff candidate on the revised division calendar.

### Who blocked on the handoff

On the revised calendar, the same three depth-chart choices produced 144 named perimeter blocks in 102 team games over two seasons per career. Reconstructing assignments from each play matched every player’s game line, the GM’s team totals at season end, and the season line in each blocker’s career history. The named lead held the edge on 97 handoffs and the defender stayed outside on 47. The six receiver stat lines and the sampled plays matched the earlier build. Use `--verify-blocks` with the same replay arguments. [Season totals and player lines](six-seasons-of-perimeter-blocks.json)
