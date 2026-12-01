# Kick and punt return personnel

The ordinary Windows replay starts a North Sound career with seed 111428. It works out four WR/CB prospects, signs WR Abraham Walden in 2027 free agency, drafts CB Darius Russell and keeps these players at cutdown. A separate command reopens that save to change personnel, completes all 17 regular-season games, and reopens the year-end player cards. Each output folder must be new. A save contains a generated career UUID; the athletes, choices and fixtures are reproducible across runs on the same source.

```powershell
python play_return_season.py prepare RELEASE_ENGINE.exe camp
python play_return_season.py season RELEASE_ENGINE.exe camp/opening.career baseline
python play_return_season.py season CANDIDATE_ENGINE.exe camp/opening.career automatic
python play_return_season.py season CANDIDATE_ENGINE.exe camp/opening.career wr-on-kicks --kr 1610 --pr 1510
python play_return_season.py season CANDIDATE_ENGINE.exe camp/opening.career cb-on-punts --kr 1510 --pr 1643
python check_camp.py CANDIDATE_ENGINE.exe camp/cutdown.career assigned-in-camp
```

`weeks.json` contains each opponent, received kicks, the first following scrimmage snap, named medical exits, player game lines and weekly availability. `closed.json` contains the final roster cards. For exact comparisons normalize Swift's encoded dictionary of WR alignment and stats in `film.receivingAlignment.locations` to a map. Its serialized key order varies between processes. Ordinary returns coincide exactly when coach selection is left on. The compact Windows accessibility test uses its own verified noninteractive desktop.

```powershell
.\private-depth.ps1 -Executable CANDIDATE/SundayPersonnel.exe -CareerFile camp/opening.career -CareerID CAREER_UUID -Log C:/scratch/depth-check.log
```

`ObserveReturnWork.swift` holds the opening rosters and weekly scouting plans fixed for a matched comparison against the club’s 17 scheduled opponents, eight complete games apiece. This controls the opponent and the personnel available at kickoff. The regular-season replay separately follows medical and weekly roster changes. The Swift observer reads the game's fatigue immediately before and after each return. Build and run it as described at the top of the source. The career directory should contain a file named `CAREER_UUID.career` with the saved opening roster. Omit the optional returner IDs for automatic coaching. The comparison of real first offensive snaps takes NFL play-by-play and charted personnel with `measure_nfl_reentry.py`; player game roles and participation coverage are stated in that script.

The 2027 release and candidate both gave Walden 22 KR for 512 yards, eight PR for 36, and zero offensive snaps under the coach. Choosing WR1 Mateo Hayes at KR and Walden at PR produced 18 KR for 490 for Hayes, and 28 PR for 258 for Walden. Hayes went out of the game on a 23-yard Week 3 return. Alternatively, Walden returned 45 kicks for 1,023 while starting corner Sterling Miller returned 21 punts for 165. This comparison uses 8cb1b3d for the released baseline, and c967a47 for separate optional return duties. The latter passed 10 focused Swift cases, real pre-cutdown and Week 1 saves, and the 760 × 545 native Windows flow.

Earlier gameplay let the existing scrimmage workload affect who took the kick, but none of 824 recorded returns, including 486 gaining 20 yards or more, charged the returner any game fatigue. The long-gain examples, code and statistics are tracked independently. [Personnel choice](https://github.com/MPags02/sunday-personnel/issues/140) · [Live return workload](https://github.com/MPags02/sunday-personnel/issues/142) · [Seattle on kick and punt return duties](https://www.seahawks.com/news/top-2026-training-camp-storylines-does-rashid-shaheed-still-handle-both-return-jobs)
