# Declining offensive holding after a fourth-down stop

On fourth-and-one at the opponent’s 22, Blue Ridge QB Damian Diallo missed Adam Cameron. The original defense accepted holding on Walter Dixon. That let Blue Ridge kick a field goal on the replay. The updated defense took the football at its own 22. This happened in a normal signed Windows career, seed 28571, Week 8, play 75. [Issue #165](https://github.com/MPags02/sunday-personnel/issues/165)

## NFL comparison

Rule 14 gives the offended team the choice to decline. Houston made both choices against Dallas in the same game. The Texans kept a fourth-down incompletion despite tight end Luke Schoonmaker’s hold, then erased a later 20-yard completion by accepting a hold on tackle Asim Richards. Green Bay likewise kept Quay Walker’s fourth-down sack against Miami. [NFL rulebook](https://operations.nfl.com/the-rules/nfl-rulebook/) · [Houston–Dallas, third quarter](https://static.www.nfl.com/image/upload/v1732015858/gamecenter/ae9d82c3-1312-11ef-afd1-646009f18b2e.pdf#page=12) · [Houston–Dallas, fourth quarter](https://static.www.nfl.com/image/upload/v1732015858/gamecenter/ae9d82c3-1312-11ef-afd1-646009f18b2e.pdf#page=14) · [Miami–Green Bay](https://static.www.nfl.com/image/upload/v1732880092/gamecenter/45c0e9ec-1313-11ef-afd1-646009f18b2e.pdf#page=15)

Five NFL regular seasons, 2021–25, yielded 40 fourth-down scrimmage plays with one explicit offensive-holding call and a recoverable result. Defenses declined all 22 stops and accepted all 18 conversions. Kicks and multiple or offsetting fouls were excluded. The rows, player matches and source filters are included. [Recorded plays](nfl-results.json) · [nflverse play-by-play and rosters](https://github.com/nflverse/nflverse-data/releases)

## Matched league schedules

The same six opening rosters and calendars played all 272 regular-season fixtures per calendar and version. These games hold personnel constant across weeks. Each fixture used the same initial seed, plans and depth chart on both sides of the comparison. A diagnostic copy of the original engine recorded the underlying result before enforcement. All 56 flags matched by fixture, snap, possession, clock, field position, distance and named player. [Original diagnostic source](https://github.com/MPags02/sunday-personnel/commit/7b278dd2f1f32414ce7f016f16a6266280ebb4de)

| Fourth-down result | Original | Updated |
| --- | ---: | ---: |
| Defense stopped the offense | 20 accepted | 20 declined |
| Offense reached the line to gain | 36 accepted | 36 accepted |
| Total points in 1,632 games | 67,561 | 67,473 |

The 20 stops included eight incomplete passes, seven running plays, two short completions, two sacks and a QB scramble. One of the affected games changed winner. In seed 405793, Week 10, play 117, the home team originally replayed the down and punted after Francisco Dunham’s hold. Declining put the visitors on their own 48 with 9:51 left, and they went on to win 17–10. Later plays can also change when the next possession changes. [Paired outcomes](matched-calendars.json) · [Original game data](original-calendars.json) · [Updated game data](candidate-calendars.json)

## Signed Windows careers

These jobs use the playable Windows career opener, sign the first offered job and advance through ordinary weeks. All three engines loaded the same pregame save in a fresh folder for each case. The replay reopens the filed game and checks the Film and Box screens, team accepted penalties, and every player’s attempts, sacks taken, carries and rushing yards against the actual snaps. [Gamebooks and results](windows-careers.json)

| Seed, week, play | Actual fourth-down result | Defense’s choice |
| --- | --- | --- |
| 28571, 8, 75 | Blue Ridge missed on fourth-and-one at the opponent’s 22. | Takes possession. Previously Blue Ridge scored three points before giving up the ball. |
| 418937, 11, 163 | Mill Creek’s William Moore scrambled five on fourth-and-six with 34 seconds left. | Ball goes to the opposition. Moore’s filed line includes the run, three carries for nine yards. |
| 405793, 7, 105 | Flint Hills gained six on fourth-and-one. | Accepts Seth Barker’s hold. Both engines replayed fourth-and-11 from the 27 and Flint Hills punted. |

Opening the already-filed Week 8 game with the candidate preserves its 23–13 final, accepted penalty and entire save file byte for byte. Older saves do not record the result erased by an accepted hold. The change acts when the play occurs.

## Replay

The runtime and focused tests are [eef52a8](https://github.com/MPags02/sunday-personnel/commit/eef52a84b15d0b2e6f4d649c7c8c1a6e247e4976), based on [44a750b](https://github.com/MPags02/sunday-personnel/commit/44a750b4f1681d856af3788bb999cd9c92c0554f). Build the original and candidate with their respective `Windows/build.ps1`. Set `$before` and `$after` to the two packaged PersonnelEngine.exe paths. Use fresh output folders.

```powershell
$study = 'Tools/Experiments/FourthDownHolding'
python -X utf8 "$study/replay.py" $before before-week --seed 28571 --week 8
$save = (Get-ChildItem before-week/*.career).FullName
python -X utf8 "$study/replay.py" $before original-game --checkpoint $save --play 75
python -X utf8 "$study/replay.py" $after updated-game --checkpoint $save --play 75
$oldGame = (Get-ChildItem original-game/*.career).FullName
python -X utf8 "$study/replay.py" $after reopened-game --filed $oldGame --play 75
```

To repeat the six calendars on Windows, build the diagnostic-original and candidate cores with `swift build -c release --build-system swiftbuild --scratch-path .build` in each checkout. Run the included observer against each compiled library. Set `$originalTree` and `$candidateTree` to their absolute directories.

```powershell
& "$study/build-observer.ps1" $originalTree "$study/main.swift" "$PWD/original.exe"
& "$study/build-observer.ps1" $candidateTree "$study/main.swift" "$PWD/candidate.exe"
$seeds = 28501, 91837, 71318, 962003, 405793, 1127017
./original.exe @seeds > original.json
./candidate.exe @seeds > candidate.json
python -X utf8 "$study/compare.py" original.json candidate.json
python -X utf8 "$study/nfl.py" path/to/season-csv-files
```

`career_search.swift` finds additional signed-career witnesses when linked against the diagnostic-original core. The runtime changes one decision after a live holding flag that the game already called. Earlier downs, other fouls and uncalled contact remain outside this comparison.
