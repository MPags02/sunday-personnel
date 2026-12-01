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

### Conditional return-job trial

The [candidate](https://github.com/MPags02/sunday-personnel/commit/8d1ea16cdee6811023f80ee8641de3a7c1b0c88b) first checks the player's prospective scrimmage rank, his actual healthy return competition, and the fraction of the season the job would be available. It evaluates kick and punt returns independently from receiving and coverage. Raw return yards include blocking and field position. With limited tape the projection moves toward 25 kickoff yards or 10 punt yards, compared with 25.3 and 10.8 in this opening league. A lost punt also costs possession. A return touchdown already contributes the yards on that play. The salary adjustment is bounded by one specialist's base salary at this cap. These are gameplay estimates.

Build the Swift observers against the matching optimized module and library. Use `-D RETURN_MARKET` for the candidate and omit it for the released control. Use `ObserveReturnMarket` to generate the paired files and optionally append `--signed PATH` to see which differences involved a real funded buyer. `ObserveFundedCalls DIRECTORY UUID PLAYER` prints the ranked alternatives and settled bid. `ObserveReturnCutdown DIRECTORY UUID` verifies and records each club's 53, regular-season cap and individual seats from a cutdown save. Both arms of `play_return_offers.py` save the six bidding rounds and reopen the signed careers.

```powershell
python open_return_markets.py $control .\markets 620322 71084 441927
$id = (Get-ChildItem .\markets\71084 -Filter *.career).BaseName
& $observer .\markets\71084 $id 913 .\bradford
python play_return_offers.py $candidate .\bradford .\cedar --player 913 --annual 10500 --guarantee 14000
python follow_signed_returner.py $candidate ".\cedar\actual\$id.career" .\season 913
python play_last_spot.py $candidate .\season\cutdown.career .\last-spot 3027012
python check_return_retention.py $control $candidate $authentic2026Retention .\old-file
```

In seed 111428, Big Bend priced Walden's actual returns at $1.85M and the paired film at $750k. Tidewater stayed at $750k on both. Full spring calls still sent him to Cascade Ridge at minimum salary. Redwood's funded fallback after Tyler Richardson signed elsewhere paid Reuben Flores $10.374M on his real tape and $10.192M on the paired tape, with two bidders in either case. Redwood drafted two receivers, opened Flores at WR3 and handed 65 kickoff returns to RB Ricardo Marshall. Flores recorded zero kick/punt returns and 1,088 receiving yards. At North Sound, accounting for Richardson's proposed starting work removed the first trial's $1.2M return premium.

In seed 71084, Cedar Falls valued Rowan Bradford at $10.75M with both return jobs, versus $8.80M with the same nine-catch, 105-yard receiving season and the paired return film. The same GM offer landed him on both branches. After a normal draft, the actual-tape signing opened at WR6, caught five passes for 46 yards, returned 13 kicks for 404 yards and 16 punts for 177 yards, and lost two of three muffs. On the same Cutdown screen, protecting rookie OT Levi Phillips cost TE Nolan O'Brien his opening spot. Bradford made both legal rosters.

In the same market Anthony Lawson signed earlier after his better tape. Fox River funded a three-year $12.171M/yr fallback with $14.24M guaranteed in round one. The weaker-tape twin was still available in round two when Magnolia offered four years at $13.412M/yr with $39.163M guaranteed among seven bidders. This is a price comparison across different rounds and rivals.

The candidate changed the club's dollar quote on 84/864 player-club pairs in seed 111428, 54/704 in seed 620322, and 70/640 in seed 71084. Two untouched cutdown saves yielded the same final 53 for all 64 club decisions on both engines, including several receivers and backs with prior return production who were released. An authentic 2026 retention save had 4,113 unclassified returns; all 353 free-agent position grades, role labels and annual estimates matched after opening, advancing and reopening on both games. [Football reference on actual punt-return opportunity counts](https://www.nfl.com/stats/player-stats/category/punt-returns/2025/reg/all/puntreturnslong/desc)

On the integrated game including both depth designations and club-specific return pay, `check_assigned_job_quote.py ENGINE SPRING.career EMPTY_OUTPUT --player 913` uses the same Cedar Falls spring. Bradford's reserve WR grade remained 72–82. Both return jobs available paid $10.75M. Assigning incumbent Ian Ahmed PR1 left a KR quote of $9.30M. Giving Ahmed both jobs left $8.80M, which survived a save/reload. Clearing the assignments in reverse order restored the original estimates.
