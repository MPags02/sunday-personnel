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

With Walden fixed on kicks, the 136-game punt comparisons gave rookie CB5 Darius Russell 169 returns for 1,225 yards and 11 muffs. Veteran CB1 Sterling Miller fielded 171 for 1,498 and muffed six. Russell's position workout had placed his closing speed at 62–80, strength at 48–66 and stamina at 40–62. His file had no punt-return sample when chosen.

The independent exertion candidate gave returning WR1 Mateo Hayes his next offensive snap on 268 of 279 eligible kickoff returns, versus 269 of 269 before. In Week 1 against Rain City, game seed 111428800, both versions gave Hayes 69 kickoff yards on play 106. In the candidate, Damian Beck, Dante Bowen and Rory Harlan took the next offensive snap while Hayes rested. The observer excludes a changed half and a new intervening kick when identifying the next possession. Halftime and the beginning of overtime clear accumulated work, including that of a player who returned the last kick of the half. Punt muffs that did not become a running advance remain ledger entries without a runback workload. [Returner exertion source and regression](https://github.com/MPags02/sunday-personnel/commit/d4c0baf6f57475fe81cec864127ba5c32565b87c)

For comparison, high-offensive-use NFL players (at least 65% of that club’s measured offensive game snaps) took the next offensive snap after 32 of 53 eligible kick returns in 2024 and 57 of 89 in 2025. The punt counts were 45 of 61 and 56 of 93. These different players and personnel groupings give a check on substitution variety, without establishing a universal bench rate or isolating the effect of fatigue.

## Return production and real offers

The opening 2027 market in seed 111428 includes 27 free agents with at least five typed kick or punt returns. The comparison changes each player's recorded return production on its own. It holds his number of opportunities, historical scrimmage film, special teams snaps, tackling, punt handling, age, health, skills, roster rivals, cap and bidder constant. Each runback becomes 18 kickoff yards or four punt yards and no touchdown. Those are contrasting outcomes for the experiment, not prices or standards for a good return.

Build `ObserveReturnMarket.swift` with the 8cb1b3d game module and library as shown at the top of the file. Use the normal packaged Windows engine, with no additional return depth feature required. In a new working directory, the following PowerShell steps produce both saved arms from scratch. Substitute absolute paths for the engine, observer executable and Python scripts.

```powershell
python play_return_season.py prepare $engine .\career
$id = (Get-ChildItem .\career -Filter *.summary).BaseName
New-Item -Type Directory .\open-market | Out-Null
Copy-Item .\career\market.career ".\open-market\$id.career"
& $observer .\open-market $id 1510 .\pair
python play_return_offers.py $engine .\pair .\waiting --annual 0
python play_return_offers.py $engine .\pair .\bidding --annual 1650
```

Across 864 player/club pairs, no club valuation, agent valuation or camp recruiting grade changed. Abraham Walden's real film showed 42 kick returns for 900 yards, 13 punt returns for 222 yards and two return TDs. His paired film showed 42 for 756 and 13 for 52 without a score. His seven catches for 50 yards stayed fixed. North Sound estimated $750,000 per year for both and the agent valued that North Sound job at $1.05M in both. With no human bid Cascade Ridge signed him for two years at $750,000 per year with $360,000 guaranteed either way. Replaying with a human offer, North Sound signed him for two years at $1.65M per year including $2.4M guaranteed in both cases. Each signing came from one funded bidder in its round.

This controls the treatment of recorded output; field position, coverage, directional kicks and limited samples would matter to a better comparison. A real precedent is Dallas re-signing its All-Pro returner after he scored on both types of kick. [Cowboys announcement](https://www.dallascowboys.com/news/kavontae-turpin-agrees-to-terms-with-cowboys-on-3-year-deal)

The observer also appends the same healthy signing independently to each untouched spring roster and asks the existing special teams coach who gets the job. Eight clubs changed their default kick returner and nine changed their default punt returner. Big Bend would give Walden the punts in place of Alec Clemons (23 for 43 yards). Tidewater would keep Daniel Ferguson (eight for 188 yards and a touchdown). Both still quoted Walden the same $750,000 reserve-receiver salary in both return-film arms. These are spring depth projections before camp and matchup-specific plan changes.
