# Interception returns and the next possession

Across 1,632 full games, the simulation produced 2,409 non-scoring interception returns from between the goal lines. None gained 14–19 yards. In the five-year NFL sample, 127 of 1,512 comparable returns gained 14–19. Houston CB Vernon Hargreaves gained 18 and was pushed out at Jacksonville’s seven. [Field-return issue #173](https://github.com/MPags02/sunday-personnel/issues/173) · [Houston’s account of the play](https://www.houstontexans.com/news/texans-defense-gets-pair-of-ints-vs-trevor-lawrence-in-2nd-quarter)

| Catch and outcome | Six simulated regular-season calendars | NFL regular seasons, 2021–25 |
| --- | ---: | ---: |
| Interceptions caught between goal lines | 2,463 | 1,679 |
| No return yards | 167 (6.8%) | 591 (35.2%) |
| Returned for a touchdown | 54 (2.2%) | 167 (9.9%) |
| Non-scoring returns of 14–19 yards | 0 of 2,409 | 127 of 1,512 |
| Non-scoring returns for a loss | 0 | 12 |
| Non-scoring returns of 71+ yards | 0 | 2 |
| Interceptions caught in or at own end zone | 175 | 212 |
| Own-end-zone interceptions ending in a touchback | 175 (100%) | 159 (75.0%) |

The current resolver chooses either 0–13 yards or 20–70 after a catch in the field. Six scores ended at a goal line 14–19 yards away. Two additional simulator interceptions were caught at the *opponent’s* goal plane for immediate scores. Those two do not enter the field or own-end-zone denominators. Return gain is independent of the interceptor’s speed and which offensive players can pursue him.

Of the 212 NFL own-end-zone picks, 51 were returned without a score and two became touchdowns. Denver’s Pat Surtain II scored on a 100-yard interception return against the Raiders in 2024. The original simulator awards a touchback at the 20 every time. This is a separate decision from what happens once the defender commits to a return. [End-zone issue #174](https://github.com/MPags02/sunday-personnel/issues/174) · [Official Denver–Las Vegas gamebook](https://static.www.nfl.com/image/upload/v1728302437/gamecenter/7d40cd7a-1312-11ef-afd1-646009f18b2e.pdf#page=7) · [NFL rulebook](https://operations.nfl.com/rules-officiating/2026-nfl-rulebook)

## Signed Windows careers

The first offered GM job was signed on seeds 168817, 507301 and 640239. Each team played 17 games and reopened at the end of the season. The three sets of gamebooks contained 87 interceptions, including seven in the defender's own end zone. Each name in the snap log was matched to the defensive unit. Individual interception-return yards and touchdowns reconciled in 80 defender-game boxes. The next snap matched the ending yard line on same-quarter, non-scoring plays. [All three careers](signed-careers.json)

- In seed 168817, Week 6 play 57, Mill Creek LB Emmanuel Carroll intercepted at his own 39 and returned 52 yards. His team started at the opposing nine.
- In the same career, Week 11 play 67, Silver Basin CB Levi Taylor secured the ball at his own 42 and earned zero return yards.
- In Week 5 play 60, Flint Hills CB Silas Jefferson intercepted in his own end zone against Mill Creek. The next possession began at the 20. The filed Windows row showed the interception and its empty return cell.

## Sources and replay

The six full 272-game calendars hold opening rosters constant across weeks. Each game starts from that week's opponent plan. The signed Windows careers independently advance through the normal league schedule and changing player availability. The native observer ran on an optimized library whose PersonnelCore sources match public [cfc894e](https://github.com/MPags02/sunday-personnel/commit/cfc894e9728bb89c11197685333aa390f115e68e). [Game and position distributions](league-calendars.json)

The NFL study starts with 2,055 official regular-season interceptions, excluding two-point tries. It removes 164 plays with a foul, fumble or lateral and matches the other 1,891 to an explicit official catch spot, named interceptor and return yards. It uses the stated spot and same-season roster position. A tackle/first-contact tracking dataset from 2022 Weeks 1–9 contained no intercepted passes, so it cannot calibrate the first tackler or separation on these returns. [NFL measurements and named examples](nfl-results.json) · [nflverse play-by-play and rosters](https://github.com/nflverse/nflverse-data/releases)

From this branch set `$engine` to the packaged Windows PersonnelEngine.exe and `$checkout` to the source directory where `swift build -c release` produced the release module. Use a fresh directory for each Windows career.

```powershell
$study = 'Tools/Experiments/InterceptionReturns'
python -X utf8 "$study/season.py" $engine mill-creek 168817
python -X utf8 "$study/season.py" $engine second-career 507301
python -X utf8 "$study/season.py" $engine third-career 640239
& "$study/build-observer.ps1" $checkout "$study/main.swift" "$PWD/returns.exe"
./returns.exe 507301 168817 640239 542377 716181 761813 > league-calendars.json
python -X utf8 "$study/nfl.py" path/to/season-csv-files
```
