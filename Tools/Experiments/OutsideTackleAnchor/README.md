# Choosing between two tackles at the same pick

Seed 106724 placed Dallas Fox and Russell Dennis on the board together at pick 60 for Cedar Falls and pick 42 for Bayou Port. Cedar Falls kept the GM who scouted these players. Channel Bay let him go. After taking the Bayou Port job he filed fresh film and workouts with the new staff. The first season ran on published source c33a4df and the two old boards were reopened on the [review source for issue 137](https://github.com/MPags02/sunday-personnel/commit/abf3278319bb8afc7cf39c18f27249b65bfc09f7).

### What the GM could know

Cedar Falls saw Fox use his hands well and test well enough to mirror a wide rusher. Dennis’s school provided help on 348 of 390 pass sets. His scout graded 29 of 42 solo sets as wins. The 25 pressures allowed covered the whole season. College sacks allowed were uncharted. Dennis’s workout put his anchor at 75–95 and his movement at 43–63. His original pass-protection takeaway asked whether he could block alone and credited only the film scout.

The review build projects that Dennis can hold his ground against a tight rush. His report names workout scout Theo Fowler and preserves the actual evidence and its uncertainty. The Cedar Falls role range moves from 62–80 to 63–81. Bayou Port independently measured a strong anchor. Fox’s wide-rush projection survives on both boards. At 760 × 545 the player’s complete takeaway, Draft player and Individual ratings were visible without scrolling on the Cedar Falls board. [Saved reports](old-saves.json)

These assignments also appear separately in real scouting. Lance Zierlein described Kelvin Banks’ slide quickness against speed and his need to improve his anchor against power. On Sunday Personnel’s edge set, the rusher’s width and speed advantage determine how much of the outside block tests the tackle's feet versus his base. The scout uses a neutral opponent for his role range. The exact matchup comes from the game. [NFL.com prospect report](https://www.nfl.com/draft/tracker/2025/prospects/ot_texas)

### What happened in the rookie seasons

The GM placed his selected player at OT2 in each timeline. Both completed all 17 regular-season games. Each season and the quarterback’s record were independently replayed from the original job offer and reopened.

| Club and scheme | RT | Sacks allowed | Pressures allowed / charted matchups | Team sacks / charted dropbacks |
|---|---|---:|---:|---:|
| Cedar Falls, spread vertical | Fox | 10 | 46 / 406 | 42 / 763 |
| Cedar Falls, spread vertical | Dennis | 7 | 42 / 358 | 38 / 682 |
| Bayou Port, wide zone | Fox | 6 | 30 / 302 | 26 / 572 |
| Bayou Port, wide zone | Dennis | 6 | 43 / 295 | 26 / 550 |

Cedar Falls QB Kareem Chapman threw for 4,072 yards with Fox and 4,085 with Dennis. Backup Louis Cooper attempted 97 passes in the Fox career and nine in the Dennis career. Quarterback Emerson Robinson took 26 sacks in each Bayou Port career. The full records preserve each quarterback, the individual lineman’s available protection, chip work and named opponents. [Four reopened rookie seasons](rookie-seasons.json)

### The following season

All four rookie seasons were resumed on the review build. The GM made no further depth moves for these tackles. In 2028, Cedar Falls’ Fox allowed 7 sacks and 23 pressures on 300 matchups. He left the Week 9 game, missed three competitive games, and José Hart played 169 scrimmage snaps in his place. Dennis allowed 7 sacks and 38 pressures on 331 matchups in the other career. On Bayou Port’s rival club reports, Fox allowed 4 sacks and 12 pressures on 104 matchups after opening at OT2. Dennis opened at OT1 and allowed 1 sack and 17 pressures on 132. Each career file was reopened and its headline reconciled against the season ledger. [Four second-year files](second-seasons.json)

### Same teammate and opponent controls

The complete-game observer replaced only the starting right tackle in each club’s frozen Fox opening lineup. It used the same 96 seeds with two actual fronts. Separate controls gave Dennis an anchor of 45 or 95 with all his other abilities fixed. There are 1,536 games across two clubs, two opponents and four tackle versions. A named matchup requires the game's actual blocker and rusher assignment. Pressures include the first or additional recorded threat. Mean release time counts completed, incomplete and intercepted passes.

| Club | Named rusher | Pressures / matchups with anchor 45 | With anchor 95 |
|---|---|---:|---:|
| Cedar Falls | Edwin Francis, Prairie City | 171 / 1,688 | 144 / 1,728 |
| Bayou Port | Edwin Francis | 118 / 1,281 | 98 / 1,266 |
| Cedar Falls | Casey Lane, Cypress City | 413 / 1,616 | 352 / 1,581 |
| Bayou Port | Casey Lane | 305 / 1,214 | 310 / 1,241 |

For the Bayou offense, changing the anchor reduced Francis's named pressure rate from 9.2% to 7.7%. Against the faster, wider Lane it was approximately flat. The tackle’s measured skill can inform a selection without guaranteeing a season sack total. The paired gamebook rows include total release seconds and the number of throws with a measured release. [Matched football results](matched.json)

### Other tackle profiles

Four draft classes produced 98 film-and-workout files. Twenty-nine tackles had a directionally clear anchor and uncertain movement. Two had opposite findings. Franklin Torres could mirror a wide rush but risked being driven back. Brett Serrano could hold his ground but risked losing outside to speed. With only 36 solo sets, Jacob Romero’s report credited the anchor shown in drills and retained the limited-film qualification. Twenty files had inconclusive measurements for both athletic assignments. [Class audit](four-classes.json)

### Repeat the comparison

1. Build the Windows engine on c33a4df. From this directory run <code>python windows.py BASE/engine/PersonnelEngine.exe ORIGINAL</code> with a new output directory. This replays both job offers, scouting visits, four drafts, all four rookie seasons and the reopened roster files. It also preserves the two opening personnel groups and two real opposing fronts.
2. Build the linked review commit. Run <code>python reopen.py REVIEW/engine/PersonnelEngine.exe ORIGINAL NEW_REPORTS</code>. To reproduce the original reports use the same command with the baseline engine and a separate output directory.
3. To repeat the 1,536 complete games, compile <code>main.swift</code> by itself against the optimized, testable PersonnelCore module for c33a4df. Run <code>match.exe ORIGINAL 96 RESULT.json</code>. Compile <code>files.swift</code> separately against each version and run <code>files.exe CLASS_FILES.json</code> for the four-class check.
4. To check both on-clock cards on a nonvisible Windows desktop, run <code>.\compact.ps1 -Executable REVIEW/SundayPersonnel.exe -ClubSaveDirectory ORIGINAL/club2 -PrivateDesktopSource PATH/PrivateQaDesktop.cs -Log review.log</code>. Use the baseline executable with the additional <code>-Baseline</code> switch for the original behavior. The script verifies the private desktop before starting the game. [Shared private-desktop helper](https://github.com/MPags02/sunday-personnel/blob/161453dee84e61bed6c09a0b2c4e5bcaee8c4de6/Tools/Experiments/InteriorRunRecognition/InteriorStyle/Field/PrivateQaDesktop.cs)
5. Run <code>python second_year.py REVIEW/engine/PersonnelEngine.exe ORIGINAL YEAR_TWO</code> to play and reopen the four following seasons, including the cases where the GM has to follow his earlier player on a rival club report.
