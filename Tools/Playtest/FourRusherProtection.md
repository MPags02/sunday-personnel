# Four-rusher protection experiment

This branch is held for playtesting. A four-man front gives the opposing end a real tackle, a chance to earn the first pressure, and time to counter if the first move loses. A back or tight end who chips stays with the opponent chosen before the rush. Screens and a tackle already assigned to a safety retain their previous assignments.

## Reproduce the calendar

Run the following from this branch with Python 3 and Swift installed. The compressed fixture contains all 272 pairs of fictional 2027 rosters, their listed depth, eligibility, plans, and original game seeds. The expanded objects matched all 272 inputs. The calendar SHA-256 is `e5e31f4f1f0e3a9987292bfd74174294506102c680e6f1a33f10d0bc15f3643a`.

```shell
python Tools/Playtest/run_protection_calendar.py --study edges
python Tools/Playtest/run_protection_calendar.py --study ledger
python Tools/Playtest/run_protection_calendar.py --study switch
```

For comparable control ledgers, pass `--source` pointing to a checkout of `3bbea19e` for the published front or `0225e32a` for the two-defensive-tackle trial. The observer also repeats the same eligible pass call using the same players, coverage and draws with the second edge switched off. Those replays answer what changed on one snap. The three calendars let altered plays change subsequent downs and possessions.

| Regulation, 272 games | Published front | Two inside rushers | All four |
| --- | ---: | ---: | ---: |
| Dropbacks | 20,219 | 20,306 | 20,057 |
| Pressured dropbacks | 4,476 | 4,689 | 4,812 |
| Sacks | 1,064 | 1,138 | 1,190 |
| Sacks charged to centers | 88 | 82 | 91 |
| Sacks charged to guards | 370 | 468 | 455 |
| Sacks charged to tackles | 381 | 362 | 391 |
| Players with at least 10 sacks, including half credits | 15 | 27 | 33 |
| Points scored | 11,333 | 11,341 | 10,833 |

In the all-four calendar, 16,856 dropbacks supplied distinct matchups to both tackles. There were 2,635 screens and 566 tackle-to-safety assignments. Every graded tackle and end was on the field. The added end earned 897 first and 81 additional pressures. On these exact same 16,856 calls and draws, the one-edge control produced 3,869 pressures and 993 sacks. Both edges produced 4,039 and 1,030. Each team pressure still counts only once. The game-book player sample includes overtime in its charted set totals. The sack and scoring table uses regulation plays throughout.

Two ordinary Windows saves used Golden Gate, seed 84681. Keeping Darnell Carter at right tackle produced 28 sacks allowed on 642 charted sets. Moving Edgar Ramírez up to OT2 and reopening the save kept his promotion. In Week 1, Q4 at 6:12, Cecil Gallagher beat Ramírez while Joshua Marshall faced Asher Mason on the other edge. Ramírez finished the year with 13 sacks on 592 sets. Carter’s playing time in that second career changed with injuries. The full-season comparison includes those differences.

## Why the experiment is held

Twelve focused native tests passed, including legal edge assignments, chip identity, sack responsibility and older film. The broad native run executed 472 cases. Six cases failed with 890 assertions. The chip/first-pressure opponent case accounted for 815, live assignment reconciliation for 36, coach response for 13, the physical rush-approach bound for 13, catch-pursuit angle for 11 and the archived edge pickup for 2. The trial retains all six failures for review.

The all-four calendar charged 129 sacks to left tackles and 262 to right tackles, despite both tackles receiving an assignment on every eligible four-rusher snap. PFF charged 77 to left tackles and 82 to right tackles on 519 official sacks in 122 actual games. A sack can have multiple or no graded blockers. The actual NFL had a median of 17 players with ten sacks during 2021–25.

Across the first eight weeks, among players with at least 80 named opponent-tackle matchups, 43 of 73 game ends faced both tackle slots. The median share against their less frequent opponent slot was 5.9%. The real chart identified 66 of 66 ends facing both slots, with a median share of 23.5%. The game also has very few pressures by both ends before the throw. On 8,705 four-rusher, five-blocker calls, there were 14 by both ends. The 2021 comparison found 69 in 2,859 matched calls. PFF's pressure grade, tracking proximity, and the game's arrived-before-release rule have distinct definitions.

Use the original NFL Big Data Bowl 2023 scouting file and nflverse's 2021 season play-by-play for the position study. It filters to legal regular-season dropbacks and joins the tackle's charted first opponent to a named outside defender actually rushing. The rusher must be charted at LE, RE, LEO, REO, LOLB, or ROLB. A tackle’s sack charge uses official team sacks and each charted blocker’s actual assignment, including any shared responsibility. [NFL Big Data Bowl 2023](https://www.kaggle.com/competitions/nfl-big-data-bowl-2023/data) · [nflverse play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [NFL pressure methodology](https://www.nfl.com/news/next-gen-stats-introduction-to-pressure-probability)

```shell
python Tools/Playtest/tackle_edge_sides.py play_by_play_2021.csv.gz pffScoutingData.csv
```

## How the extra sets affect player valuation

The existing benchmark gives the first and second matchup in one lane the same expectation. In 272 whole game books, including overtime, published tackles had 2,034 first pressures allowed versus 2,854 expected on 20,982 sets. The all-four trial recorded 2,185 versus 5,117 expected on 37,692 sets. Guards went from 1,755 observed / 1,780 expected to 2,087 / 3,073. Centers went from 478 / 457 to 354 / 740. In the saved Golden Gate career Griffin Scott’s 598 sets had 15 first pressures against a role expectation of 57.32. Camp and contract models use this comparison. Expanding the tracked matchups requires checking those reference rates on the new population.

## Which end faces which tackle?

On 8,705 ordinary four-man rushes with five linemen in protection, the higher-graded tackle played on the left on 7,077 snaps. The end with the higher outside rush grade faced the right tackle on 6,911. Both conditions held on 5,673 snaps. The switch observer exchanges the two actual ends while keeping the same quarterback, tackles, opponent, routes and random draws. It grades each new tackle-end matchup and recalculates the pressure and throw.

| Same 8,705 calls | Original alignment | Ends exchange sides |
| --- | ---: | ---: |
| Pressures first allowed by LT / RT | 280 / 597 | 484 / 388 |
| Sacks charged to LT / RT | 53 / 103 | 83 / 65 |
| Total pressures | 1,722 | 1,716 |
| Total sacks | 442 | 425 |

Fifty-five actual ends had at least 35 identifiable tackle matchups in each four-week half. Their share against right tackles correlated at 0.785 across halves. Within that group, 190 of 240 individual games with at least 15 eligible matchups included work against both sides. The median share on the less common side in a game was 13.6%.

In the 2021 NFL sample, each club's most-used outside rusher was identified from actual tackle assignments. Together they faced left tackles 2,059 times and right tackles 2,127 times, with 283 and 284 graded pressures. Seventeen clubs' most-used ends favored the right tackle and fifteen favored the left. Pittsburgh describes T.J. Watt moving to the side on which he could better see the passer. Dallas charted 34 snaps on one edge and 21 on the other for Micah Parsons in a single game against Cincinnati. Both preferred sides and matchup-driven movement deserve representation. [Watt on his preferred side](https://www.steelers.com/news/watt-i-was-all-for-it) · [Cowboys' Parsons film](https://www.dallascowboys.com/news/3-out-charting-60-elite-plays-by-micah-parsons)
