# Reading two seasons from a player's file

Run the Windows engine headlessly. Each directory must be new. Both commands play the opening season, scout four draft prospects, draft a receiver and give him first priority on the depth chart while the GM holds his team's job. They play two more regular seasons and reopen each spring's save.

```powershell
python -B Tools/Experiments/RivalCareerHistory/replay.py <PersonnelEngine.exe> <new-directory> --seed 843917
python -B Tools/Experiments/RivalCareerHistory/replay.py <PersonnelEngine.exe> <another-new-directory> --seed 28501
```

The resulting `seasons.json` includes the observing club, original scouting file, latest coaching observation, public career rows and receiving records drawn independently from the save.

| Player | 2027 | 2028 |
| --- | --- | --- |
| Osman Richardson | Prairie City, 81/137 for 891 yards and 3 TD | Prairie City, 68/118 for 811 and 3 TD |
| Logan Sanders | Prairie City, 1/2 for 5 | Flint Hills, 0/1 for 0 |
| Tariq Andrade | Atlantic Reach, 64/116 for 697 and 2 TD | Atlantic Reach, 79/143 for 944 and 4 TD |
| Roman Burns | Atlantic Reach, 36/74 for 374 and 1 TD | Flint Hills, 14/33 for 118 |

On the original Windows engine at `bdc9f9c`, Richardson's rival history showed 888 and 929 snaps. It also had his assignment counts, but omitted his catches, targets, yards, touchdowns and club name in both rows. The corrected engine at `ca9847b` showed those figures after reopening as GM of Eastgate and then Lake City. A fresh paired run preserved the two GM jobs, draft files, season reports, player observation and all receiving totals. The rows in the optional career-history panel changed. The same fix showed sacks allowed in a third reopened career. Dallas Fox missed Week 15 in 2027 and allowed five sacks on 385 charted pass blocks that year, then six on 373 the following season. His retired teammate René Maxwell kept his existing historical results.

Atlantic Reach retained its GM. The club forecast a typical two-year gain of two to five points in Andrade's route running. Its coach reported improved route running in both spring reviews. His actual two-year change was +6.16 in the saved simulation; that value is available for this audit alone. Richardson also improved his route running while his targets and yards fell. When Burns switched teams, his previous GM kept Atlantic Reach's private observation that his strength had declined in 2027. The next year's Flint Hills assignment sample and receiving results were public. Its coaching observations stayed private.

The two-spring comparisons were made on the Windows build. The existing iPhone career history already uses the shared season-stat formatter.
