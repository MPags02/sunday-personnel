# Division games, rematches and road trips

The 2021–26 NFL schedules put 330 of 576 division games in Weeks 4–15. All 96 finales were division games. Across 288 home-and-away series, the return leg came two to seventeen weeks later. The most common gap was five weeks (31 series). The 2026 schedule includes the Giants at the Eagles and the Cardinals at the Seahawks in Week 9. [NFL schedule release](https://media.nfl.com/football-information/2026/news/2026-nfl-schedule-announced) · [NFL schedule-making process](https://operations.nfl.com/calendar-events/nfl-schedule/making-the-schedule)

Use the same schedule inputs with [the #153 game](https://github.com/MPags02/sunday-personnel/commit/36204f3bd4d40f9b26359aedc8eb13aeba53ff25) and [the #157 candidate](https://github.com/MPags02/sunday-personnel/commit/3f9a91b03cd43b9cc6fc964c59a5b5102d933a27). Compile `ObserveByes.swift` against each optimized PersonnelCore and run the two executables with individual JSON output paths. The optional `--assorted` flag adds 128 seasons with a reproducibly shuffled division finish. Supply [the published schedule table](https://github.com/nflverse/nfldata/blob/master/data/games.csv) as the last argument. The observer restores the canceled 2022 Bills–Bengals fixture to its original scheduled date for calendar comparisons. [NFL's posted 2022 schedule](https://www.nfl.com/schedules/2022/by-week/week-17)

```powershell
.\prior-calendar.exe prior.json
.\candidate-calendar.exe proposed.json
python rivalry_calendars.py prior.json proposed.json games.csv
.\prior-calendar.exe prior-assorted.json --assorted
.\candidate-calendar.exe proposed-assorted.json --assorted
python rivalry_calendars.py prior-assorted.json proposed-assorted.json games.csv
```

| Measure | #153, 32 slates | #157, same 32 | #157, 128 shuffled slates | NFL, six slates |
| --- | ---: | ---: | ---: | ---: |
| Division games in Weeks 4–15 | 0 / 3,072 | 1,656 / 3,072 | 6,640 / 12,288 | 330 / 576 |
| Division games per nonfinal week | 0 or 16 | 1–8 | 0–9 | 1–10 |
| Weeks between home and away legs | 15 | 2–17 | 2–17 | 2–17 |
| Team-seasons with a five-game home or road stand | 119 / 1,024 | 0 / 1,024 | 0 / 4,096 | 0 / 192 |
| Team-seasons with a four-game maximum | 300 / 1,024 | 21 / 1,024 | 56 / 4,096 | 5 / 192 |
| Most opponents coming off an unmatched bye for one club | 3 | 3 | 3 | 4 |

The observer pairs each fixture by ID, opponent and home team and independently compares the bye for each team. Those checks passed for all 8,704 original fixtures and all 34,816 fixtures in the second sample. Every club saw all six possible division finale opponent/venue combinations in both candidate samples. In the original 32 slates each club had only one. Across the shuffled sample, one nonfinal week had no rivalry and one had nine. Club venues and full-week rest establish the travel and recovery comparisons. Neither league's treatment here measures miles, time zones or short rest between daily kickoffs.

### Play complete Windows seasons

```powershell
python replay_rivalries.py $candidateEngine flint-two-years --reference-engine $byeEngine
python replay.py $preByeEngine prepare old-magnolia --seed 26902 --job 2
python replay_rivalries.py $candidateEngine magnolia-two-years --old-week-eight old-magnolia/week-8.career
```

The first game uses the actual offered Flint Hills job, seed 26901. Trade for Luis Young in Week 9, save, advance to the finale, read both conferences' playoff races, advance and reopen the year-one box from the second year. The other game starts from the original public `5dc503b` Magnolia save, including its preexisting Week 9 bye, live trade offer and dated prior results.

| Career | GM decisions and results |
| --- | --- |
| New Flint Hills, 2026 | Went to division rival Big Bend in Week 9 and acquired WR Luis Young at WR6. Four resting clubs added no game stats. Curtis Hernández and Levi Gray each progressed from three weeks out to two. In Weeks 15–18, Channel Bay played at Laurel City, Mill Creek, Granite Coast and Pacific Point, going 2–2. |
| Same Flint Hills, 2027 | Went to Prairie City for its Week 18 finale. Prairie City entered 8–8 outside the projected playoff field, won 31–9 and finished 9–8 as the #7 wild card. The year-one Week 8 film and box reopened as Flint Hills at Silver Basin, 17–27. |
| Existing Magnolia, 2026 | Its original Week 9 bye stood. The GM sent DT Lorenzo Ibrahim to Pacific Point for S Hunter Smith and the 2029 second. The 16 resting clubs added no game stats and all 22 observed multiweek active-roster injuries advanced a week. North Sound retained its already scheduled five road games in Weeks 14–18. |
| Same Magnolia, 2027 | Magnolia's bye moved to Week 11. The league's longest road run was now three. The prior Week 8 Columbia Narrows at Magnolia film reopened with its original 17–22 score. |

The two careers completed 1,088 regular-season games. The schedule's first row contained the GM's own game before and after the finale. The fresh opening matched the #153 game on all personnel, open jobs and the random state. A bye can naturally repeat in another year. Flint Hills drew Week 10 in both seasons.

The private Windows desktop check in `private-deadline.ps1 -Finale` reopens `flint-two-years/second-before-finale.career` with its actual career UUID. At 760×545 it opens Standings → Season schedule. The action and the complete first matchup row, including both clubs and “Upcoming,” were inside the window without scrolling. The row's selected detail read “Flint Hills Copperheads at Prairie City Bison.” Other league games remain below.
