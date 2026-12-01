# Checking what a small college film sample can tell a GM

On Windows at Blue Ridge’s 2027 third-round selection, pick 80, the GM could take either Samir Acosta or Hugo Boyd at guard. Both had a filed movement-blocker study. Acosta’s scout projected 47–69 movement speed after 20 reach blocks. Boyd’s projected 38–52 after 92. The underlying skills on these same dates were 35 and 55. A workout brought their ranges to 40–56 and 43–55. The tests treat the underlying attributes as an audit reference. The GM sees the earned ranges, film and workout.

Two copies of the same on-clock save produced two actual rookie seasons. Both guards started camp at OG4; the GM promoted either to OG1, closed the game, reopened it and played all 17 games. Acosta had 451 run-blocking snaps (179 wide zone), Boyd 417 (199 wide zone). These are opportunities. They do not establish an individual block win or explain all of the difference between the teams' rushing results. The archived cards and individual game calendars are in `results/`.

Sun Valley provides a second scout comparison. Everett Grant’s 25 movement blocks produced a speed range of 67–89 (actual 53); Jeremiah Burns’s 58 produced 64–80 (actual 83). Independent position workouts distinguished the two, 57–71 versus 66–80. The retained clock is pick 7 because one of those guards had already gone by the club’s second-round pick. We did not count Sun Valley as a realistic second-round draft fork.

For the population study, every player from each ordinary new career got separate copies of a week-one GM visit budget. We filed an individual workout, an individual interview, each eligible role film, and each available film plus workout and interview. Only after reading the public ranges did the observer read the corresponding hidden skill. The twelve discovery classes use seeds 88321–88332. Among guards with up to 30 reach blocks, the average movement estimate was 7.15 points high across 99 prospects. The 67 tackles averaged 6.03 high. Corner, receiver, linebacker and running-back film speed estimates with equally small samples each averaged within one point. Eighteen new classes, seeds 88371–88388, were reserved for model evaluation.

The NFL Next Gen Stats draft team uses position-specific models and evaluates physical testing separately from production. The 2024 line workouts offer concrete examples of evaluators cross-checking measured splits against how a player actually moves in field drills. The game’s existing movement scale is its own scale. [Next Gen Stats draft methodology](https://www.nfl.com/news/next-gen-stats-draft-model-can-predict-prospects-pro-success-0ap3000001103347) · [NFL offensive line workouts](https://www.nfl.com/news/2024-nfl-scouting-combine-stock-up-stock-down-day-4-five-offensive-linemen-star-in-indianapolis)

### Replay

Use a private copy of the Windows engine from public `44a750b` (executable SHA-256 `D358242BB15514C035750BFC1D69835417A53600A35BA5258E96EDA5D0FF689E`). The normal GM observer starts a fresh career and keeps its saves exclusively in the named scratch folder.

```powershell
python windows.py $engine "$study/blue-ridge" 88328 OG 'Samir Acosta' 'Hugo Boyd' --round 3
python rookie.py $engine "$study/blue-ridge" 'Samir Acosta'
python rookie.py $engine "$study/blue-ridge" 'Hugo Boyd'
python windows.py $engine "$study/sun-valley" 88326 OG 'Everett Grant' 'Jeremiah Burns' --round 2
```

Build the optimized `PersonnelCore` with test support, then use its matching products directory for both `-I` and `-L`. Each TSV is independently generated from the actual hired-GM career constructor. The normal Windows sessions and this observer agree on the names, ranks, measured reps, and speed ranges.

```powershell
swiftc -O -I $products -L $products -lPersonnelCore ranges.swift -o "$study/ranges.exe"
& "$study/ranges.exe" "$study/discovery.tsv" 88321 88332
& "$study/ranges.exe" "$study/holdout.tsv" 88371 88388
```
