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

### Position and individual evidence

The original adjustment at `8b7dea0` centered film on typical line movement. It improved the 18 held-out leagues on average but missed too many genuinely quick linemen above the upper limit. The second trial at `0aee44b` lets the range extend in the direction supported by the prospect's own observations. The allowance shrinks with the proportion of the estimate supplied by the public positional baseline. A pure workout, interview, other trait, or other position retains its existing read. It adds no visible rows or labels.

| Independent classes | Sparse line films | Mean bias before / after | Mean absolute error before / after | Actual skill outside interval before / after | Mean interval width before / after |
| --- | ---: | ---: | ---: | ---: | ---: |
| 18 held out of initial fit | 316 | +6.49 / +1.14 | 8.20 / 6.52 | 84 / 31 | 22.8 / 25.2 |
| 24 untouched until final design | 392 | +6.20 / +0.89 | 8.58 / 6.83 | 105 / 39 | 23.0 / 25.7 |

The 24 untouched classes contained 94 linemen at least 18 points faster than usual for their whole-player grade. Their overall misses stayed at 16, distributed differently: 4 low and 12 high before, 1 low and 15 high after. Their average absolute error rose from 5.19 to 6.12. Among the 33 unusually quick guards, upper misses rose from eight to ten; among the 16 unusually quick tackles, from zero to one. Workouts provide an independent way to distinguish these exceptions. All 120,014 held-out control rows outside the affected source, trait and position combination had identical ranges.

On Blue Ridge’s actual pick 80, Acosta's film range changed from 47–69 to 42–64 and his cross-checked range from 40–56 to 35–53 (actual 35). Boyd’s 92-block film remained misleading, changing from 38–52 to 35–50 and his cross-check from 43–55 to 41–53 (actual 55). Both replays produced identical normal calendars and individual season lines. Two previously filed rookie reports reopened unchanged. On a third scout board, both Sun Valley outliers’ actual movement remained in the filed bands: tackle Mohamed Cobb tested at 65, inside 37–67 on thirteen movement reps and 52–71 after the workout; guard Clayton Baptiste was 76, inside 57–78 then 63–79.

To compare ordinary control and candidate builds, run `ranges.swift` against each native library then run `python compare.py original.tsv candidate.tsv results.json`. Final independent seeds were 88501–88524. `reconcile.py` checks the Windows report pair, all filed visits, every team game score, and the named player's complete season line. `archive.py` opens separate copies of an old season-end file in each Windows engine and checks that its dated draft history still contains the same original measured ranges. `results/qa.json` identifies the source, packaged executable and native test results. Actual private minimum-size UI bounds are retained separately under issue #168.

### Accessing the decision on the smallest Windows screen

The separate `b5a5103` change reorders the optional individual ratings when a GM explicitly files a role. Measured traits that contribute to the job come first. Directly relevant skills without a reading and the other position traits remain available. Clearing the role restores the position's customary order. Targeted native cases cover guards, tackles, corners and receivers. The individual iPhone report uses the same ordering; its comparison pairs equal skill IDs even when different roles were filed for the two players. Apple UI runtime verification was unavailable on this Windows host.

At the same Blue Ridge pick 80, the movement row for each guard moved from y679–754 to y515–590 within the y385–595 WPF detail viewport. The role's lead physical rating is now visible immediately after the GM opens Individual ratings. The draft action and ratings button both remain on the initial prospect card. Each previously measured or unknown range, its source, and its growth outlook compared equal by skill ID across both engines.

```powershell
python compact.py $originalEngine $roleFirstEngine "$study/blue-ridge/on-clock.career" "$study/paired-order.json"
.\private-card.ps1 -Executable $roleFirstDesktop -CareerFile "$study/blue-ridge/on-clock.career" -CareerID $id -Log "$study/viewport.log" -RequireMovementVisible
```

The Windows probe verifies its own private desktop before launching either process. `results/compact-corrected.txt` records both measured rectangles, and `results/compact-paired-order.json` records each change from Movement blocker to Pass protector to Follow club scheme.
