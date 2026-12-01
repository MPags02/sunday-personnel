# Midseason trade decisions and the deadline

`replay.py` creates new normal Windows careers and visits Office, Trade calls and Roster for weeks five through ten. It writes ordinary save files without editing them. At a saved Week 9, compare waiting against actually accepting an incoming call, or launch a real Week 7 purchase and decide whether to place the new player on the chart. Each option continues until season review and reopens the career. The report retains named pre/post team production, the calendar and full player game logs.

```powershell
$script = 'Tools/Experiments/DeadlineRoles/replay.py'
python $script $engine prepare magnolia --seed 26902 --job 2
python $script $engine calendar magnolia/week-8.career automatic
python $script $engine play magnolia/week-9.career keep --decision wait --seller
python $script $engine play magnolia/week-9.career sell --decision accept --seller
python $script $engine prepare flint --seed 26901 --job 0
python $script $engine play flint/week-7.career wait --decision wait
python $script $engine play flint/week-7.career keep-chart --decision accept
python $script $engine play flint/week-7.career change-chart --decision place
```

On the public 5dc503b game Magnolia's Week 9 Office said the club had no game that week. Its first action advanced the calendar. The trade desk contained Pacific Point's live offer for 29-year-old DT Lorenzo Ibrahim, a $5.78M increase in Magnolia's current cap room in exchange for him for the Terns' 2029 second and S Hunter Smith. Advancing to Week 10 closed the window. The same Week 8 save advanced with the multiday calendar stopped at Week 9 and exposed the notice and live call. Flint Hills 26901 and Mill Creek 26903 (job 1) also lacked the deadline when advancing one week, including periods when no rival had called.

Ibrahim's actual split after the sale was 176 defensive snaps, five pressures and 1.5 sacks at Magnolia, then 454 defensive snaps, 17 pressures and six sacks at Pacific Point. Hunter Smith entered the GM's S5 slot; he played two defensive and 128 special-teams snaps after arriving. The wait control produced 656 defensive snaps, 29 pressures and 5.5 sacks for Ibrahim at Magnolia. Week 7 buyer Flint Hills sent reserve WR Asa Knight and its 2027 third for Iron Harbor receiver Luis Young. Young had caught 16 balls for 176 yards before moving. Leaving him in the acquired WR6 slot produced 224 offensive snaps and 11 catches for 87 yards with Flint Hills. Taking the depth-placement action instead produced 649 offensive snaps and 39 catches for 408 yards. Each line comes from the actual club's regular-season record. The remaining schedule and subsequent opportunities can diverge between the alternatives.

The NFL moved the trade deadline to follow the Week 9 games in 2024. [NFL announcement](https://www.nfl.com/news/nfl-owners-extend-trade-deadline-to-follow-week-9-games-of-2024-nfl-season)

## Schedule observation

In all three normal 2026 careers every even-numbered franchise played in Week 9 and every odd-numbered franchise had its bye. `ObserveByes.swift` calls the production `CalendarMaker.regularSeason` for 2026–2057 with valid, changing standings within each division. All 8,704 games preserved 17 distinct weeks for every team. Each of the 16 even-numbered clubs had a Week 8 bye all 32 years. Each of the other 16 took Week 9 all 32 years. Of 1,024 team-seasons, exactly 512 took each week. The [official 2026 NFL bye list](https://www.nfl.com/news/2026-nfl-schedule-release-every-team-bye-week) spans nine weeks from Week 5 to Week 14. [The 2024 release](https://media.nfl.com/football-information/2024/news/2024-nfl-schedule-announced) used the same endpoints. Compile with the matching release PersonnelCore module and library and run without arguments.

`verify` compares the repaired deadline notice against the actual live calls after a reload. Give it the Week 8 career and a new directory. With `--calendar`, it uses Advance several weeks to reach Week 9. Both paths must show exactly one deadline and the correct current offer count. The replay declines all live calls, checks the updated notice, advances once and reopens Week 10. Cedar Falls 26904, job 0, adds a Week 9 game against Tidewater to the two bye controls. `private-deadline.ps1` runs the actual WPF window on a separately verified nonvisible desktop at 760 × 545. Give the packaged executable, Week 9 save, its original career UUID, a log filename, and `-WithOffer` for the Magnolia fixture. Both links were visible without scrolling; the Magnolia link opened the actual Ibrahim/Smith terms. The trade decision and ability to advance remain independent.

## New starter injuries on the same two paths

`check_injury_notice.py ENGINE.exe magnolia/week-8.career` finds DT2 Jeremiah Rollins out 18 weeks and S2 Raymond Benton out 21 after Week 8. `check_injury_notice.py ENGINE.exe flint/week-5.career` finds RB1 Taylor Abbott out seven. Advance several weeks shows their names and recovery estimates when it stops. Advance one week leads to an Office that names none of the three. Opening the most recent game's archived highlights also names none of them; each individual roster file gives the correct medical estimate. These are presentation observations on the #152 build. They do not change the medical record or roster. The script uses preference defaults on two copies of each original save.

The [weekly injury candidate](https://github.com/MPags02/sunday-personnel/commit/af8985d89795d4ba142cf7efff5a7746e55381a4) gives newly injured starters one optional entry on both paths. The medical file identifies who was starting at the time. An older explicit injury stop also identifies a starter when that historical file is unavailable. The Office removes a player after the GM assigns him to IR, after he clears, or when the date advances past the new injury. The existing medical history remains on the player’s file.

```powershell
python replay_weekly_injuries.py $candidate flint/week-5.career flint-weekly
python replay_weekly_injuries.py $candidate flint/week-5.career flint-calendar --calendar
python replay_weekly_injuries.py $candidate magnolia/week-8.career magnolia-weekly --multiple
python replay_weekly_injuries.py $candidate magnolia/week-8.career magnolia-calendar --calendar --multiple
python return_and_injury.py $candidate magnolia/week-8.career return-case --candidate
```

The GM promoted Heath Monroe ahead of Taylor Abbott. The notice still named the back who had started the game. Abbott cleared entering Week 13. At Magnolia, placing Rollins on IR immediately changed the count of two to Benton’s name and 21-week estimate. Placing Benton on IR closed the item. A separate branch kept both players on the active roster through the bye and their Week 8 injuries did not repeat in Week 10. Both players’ roster files remained accessible.

`return_and_injury.py` also uses the normal Week 8 roster to place already injured RB Tariq Powell on IR. He clears as the two defensive starters go down and a real trade call arrives. The Office puts his existing return action first. Returning him to the active roster leaves the two new injuries and the trade available. For the compact WPF check, pass `-Injuries` to `private-deadline.ps1` with Flint Hills' Week 6 save. For Magnolia pass `-Injuries -WithOffer -WithReturn` with `return-case/three-decisions-week-nine.career`. At 760 × 545, the cleared RB, two injured starters, deadline offer and weekly advance all remained visible before scrolling. Both recovery estimates fit in the two-player list; selecting the safety opened Raymond Benton's player card. The single-player route opened Abbott's compact card directly.
