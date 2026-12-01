# Who committed offensive holding?

Across 51 games played from three real signed GM jobs, all 104 offensive holding penalties named a tackle. Channel Bay’s Darnell Carey and Columbia Narrows’ Cecil Hayward were each flagged 12 times. The released engine names the formation’s tackle every time it calls a scrimmage hold. A player card or gamebook therefore gives a distorted picture of who struggled on these blocks. [Issue #169](https://github.com/MPags02/sunday-personnel/issues/169)

| First job, 2026 | Seed | Games | Holds naming a tackle | Holds naming anyone else |
| --- | ---: | ---: | ---: | ---: |
| Channel Bay Otters | 310967 | 17 | 35 | 0 |
| Columbia Narrows | 581201 | 17 | 46 | 0 |
| Cedar Falls Elk | 702351 | 17 | 23 | 0 |

Each job was signed from the opening screen and advanced one week at a time. The observer matched each named player to the 11 on the field, checked his roster position and opened the ordinary Film page. Both clubs’ plays count. The 104 flags included 50 on first down, 35 on second, 13 on third and six on fourth. The three careers were reopened at season’s end. The studied Windows engine has SHA-256 `52a871e2269d154893b12051acceb2f2c4491ef8c9145cbd358199de79cbaf5c`. [All 104 filed flags](windows-careers.json)

A separate extract of 2021–25 NFL regular-season play-by-play and same-year roster positions found 2,808 identifiable single-foul offensive holding calls from scrimmage. This includes 2,383 accepted and 425 declined.

| Named player's roster role | Calls |
| --- | ---: |
| Tackle | 999 |
| Guard | 776 |
| Center | 366 |
| Tight end | 367 |
| Wide receiver | 227 |
| Running back | 42 |
| Fullback | 13 |
| Unmatched | 18 |

The extract excludes kicks and multiple/offsetting fouls. The listed role comes from the same-season roster. The actual NFL play text seldom identifies the defender being restrained or the offensive assignment. For example, the Texans declined a hold on Dallas TE Luke Schoonmaker and accepted a later flag on OT Asim Richards. Rule 12 considers the block and its effects at the point of attack. [NFL results by down and position](nfl-results.json) · [NFL Rule 12](https://media.nfl.com/content/dam/communications/Official%20Playing%20Rules/2025%20Official%20Playing%20Rules.pdf#page=52) · [Houston–Dallas official gamebook](https://static.www.nfl.com/image/upload/v1732015858/gamecenter/ae9d82c3-1312-11ef-afd1-646009f18b2e.pdf#page=12) · [nflverse source files](https://github.com/nflverse/nflverse-data/releases)

## Replay

Set `$engine` to the absolute path of the Windows PersonnelEngine.exe. Each call creates a separate career in a fresh directory.

```powershell
$study = 'Tools/Experiments/WhoCommittedTheHold'
python -X utf8 "$study/season.py" $engine channel 310967
python -X utf8 "$study/season.py" $engine columbia 581201
python -X utf8 "$study/season.py" $engine cedar 702351
python -X utf8 "$study/nfl.py" path/to/season-csv-files
```

The football comparison uses `play_by_play_YYYY.csv.gz` and `roster_YYYY.csv` for each of the five years. The observer is based on [485d196](https://github.com/MPags02/sunday-personnel/commit/485d1960fc80982214689f6e70439361e99a044b).
## Underlying blocking assignments

A diagnostic-only build records the original snap before the flag wipes its official statistics. It reproduced all 104 original flags and outcomes. On the 56 dropbacks the named tackle always had at least one protection assignment. The same plays included 17 first-arriving guard or center matchups, eight tight ends and five backs who physically contacted a rusher, and four receiver screen blocks.

On 15 of the 48 running plays, other players had the recorded engagements. A five-yard Channel Bay jet handoff in Week 13 had receiver Malcolm Ward seal Kenneth Blair while tackle Kai O’Neill took the flag. In Week 10, guard Brett Romero lost the entry to Reuben Diallo on a three-yard loss, and tackle Simon Irving took the flag. Four other running plays included the charged tackle in the chart and 29 lacked a filed blocker at the point of attack. An uncharted assignment cannot establish which player committed an infraction. [Diagnostics](https://github.com/MPags02/sunday-personnel/commit/f7268826cb79c88f82f57ab14c6920b99b60d626) · [Matched examples](pre-enforcement-results.json)

The first correction assigned the initial interior combination when no more specific action was charted. All 816 independently seeded games matched on the clock, winners, flags and each participant’s complete box. Of 1,782 flags, this version named a guard 854 times, a tackle 517 times and a center 272 times. In ordinary handoffs the engine already evaluates both the inside and outside defenders against the runner’s initial path. The interior-only fallback overlooked the outside defender even when he was the earlier threat. The full five-test native suite specific to the trial and the previous fourth-down correction passed. [Original trial](https://github.com/MPags02/sunday-personnel/commit/859cdd000b3d04d176437a6d5295575996230e34) · [Paired results](interior-trial.json)
