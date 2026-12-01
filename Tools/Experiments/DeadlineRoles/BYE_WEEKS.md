# Testing bye weeks across careers

The 2021–2026 NFL regular seasons placed byes across eight or nine different weeks per season. Each active bye week rested two, four or six teams. The first bye fell in Week 5 or 6 and the last in Week 14. The canceled 2022 Buffalo–Cincinnati game in Week 17 does not count as a team bye. An actual shared rest week matters when assessing an opponent coming off its bye. The simulator records weeks; its calendar cannot establish hours of rest, weekday games or flight schedules. [2021 NFL byes](https://www.nfl.com/_amp/how-bye-weeks-break-down-in-nfl-s-17-game-2021-season) · [2024 NFL schedule](https://media.nfl.com/football-information/2024/news/2024-nfl-schedule-announced) · [2026 NFL byes](https://www.nfl.com/news/2026-nfl-schedule-release-every-team-bye-week) · [NFL schedule-making process](https://operations.nfl.com/gameday/nfl-schedule/creating-the-nfl-schedule).

Compile `ObserveByes.swift` against PersonnelCore from each revision. Run the resulting programs with an output JSON filename. The programs generate the same 32 seasons and exact prior standings across both builds. Compare the two exports with the following command.

```powershell
python compare_schedules.py old-schedules.json candidate-schedules.json
```

The original `47fb7cb` had two bye weeks and one possible date for each franchise. The first trial `7a1bd98` moved the dates of disjoint pairs of clubs, exchanging complete chains of games when a direct move would double-book a club. It retained all 8,704 original fixture IDs, opponents and home fields and the entire last four rounds. It also created 13 team-seasons with a six-game home or road stand and two with seven. The longest in the original was five. The later candidate ranks 24 feasible calendars for each year's drawn bye distribution by the longest home/road stretch, then the most mismatches playing a rested opponent, then repeat home or road games after the third. This preserves the observed variation in bye dates while avoiding those six- and seven-game stretches across the same 1,024 team-seasons. A home stand counts consecutive games played, including those straddling a bye. NFL schedule makers also consider road and home stretches. [NFL's account of schedule-making criteria](https://www.nfl.com/news/nfl-schedule-from-500-000-possibilities-to-a-final-one-0ap1000000161953).

`replay_schedules.py` uses the packaged Windows game. It starts a new Flint Hills career trading for a receiver during Week 9, plays through season review and the full offseason, then completes the next season. A second run starts from the archived Magnolia Week 8 created with `replay.py prepare`, verifies all 272 existing dates through year-end, makes the existing Week 9 trade, then generates and plays through the next season with its new dates. Both runs reopen a dated Week 8 or earlier game late in the following career. Bye-week clubs must add no game stats that week. Players who enter a bye with at least three rehab weeks left must recover one week under the existing medical rules.

```powershell
python replay_schedules.py $candidateEngine flint-two-seasons --seed 26901 --reference-engine $originalEngine
python replay_schedules.py $candidateEngine magnolia-two-seasons --old-week-eight magnolia/week-8.career
```

## Verified outcomes

The [candidate](https://github.com/MPags02/sunday-personnel/commit/36204f3bd4d40f9b26359aedc8eb13aeba53ff25) produced 32 distinct league bye distributions in 32 years. Every club experienced eight to ten different bye weeks. The longest consecutive home or road stretch was five in 119 of 1,024 club-seasons, compared with 128 originally. No club faced more than four opponents coming off byes in one season. Excluding games when both had rested reduced that maximum to three. No week double-booked a team. Each fixture retained its ID, both clubs and venue. Every game in Week 15 through Week 18 stayed on its original date.

| Normal Windows career | Week 9 decision | Next-season checks |
| --- | --- | --- |
| Fresh Flint Hills, 26901 | Hosted Red Mesa and acquired WR Luis Young, initially WR6. Four clubs rested. Six tested injured players on those clubs recovered one week and none of the clubs added game stats. | Bye moved from Week 10 to 11. The Week 8 24–9 loss at Silver Basin reopened with its box score at `Archive/2026125`. |
| Existing Magnolia, 26902 | Took its originally scheduled bye and traded DT Lorenzo Ibrahim for S Hunter Smith and a 2029 second. The existing 16 bye-week clubs added no game stats. All 22 tested active-roster injuries advanced one rehab week. | All 272 dates from the saved 2026 season remained intact. The new 2027 schedule gave Magnolia a Week 11 bye. The Week 8 22–17 win over Columbia Narrows reopened at `Archive/2026123`. |

Across both careers and both years, all 1,088 regular-season games finished. The fresh Flint Hills opening retained all 32 prior job records, offered GM jobs, active rosters, the game's random state and all opponents/home fields from the old engine. The complete Windows offseason regression also passed its rookie picks and faces, IR return and depth decision, year two, retirement and reopened archive.
