# From game design to an iPhone release

## Testing the football simulation

The saved-career audit groups each club's most-used passer by his official attempts in each regular-season game. A tie goes to passing yards, then player ID. It saves the name, week and club for each 400-yard performance. In three replays of the 2027 schedule on `e1b3108`, 13 of 1,632 team games had a 400-yard passer. The 2021–25 NFL had 44 in 2,718 team games. At 50 or more attempts, the counts were 2 in 25 for the sim and 16 in 79 for the NFL. Look at both how often the coach throws that much and how efficiently the passer plays in those games. [NFL play-by-play](https://nflreadr.nflverse.com/reference/load_pbp.html)

The Windows play-by-play audit reports each passer’s official line for every quarter of a featured game, including relief appearances and overtime. Add the quarter lines to reconstruct a halftime or final line. In the Week 1 test for seed 33781, Alonzo Porter threw for 89, 95, 42 and 114 yards. Jamal Miller threw for 40, 83, 79 and 80 in the same game.

Compare the passer who led each team in official attempts. On revision `cec0c3f`, three replays of the 272-game 2027 schedule produced 1,632 team games. Median attempts were 7 after one quarter, 16 at halftime and 32 at the final whistle. The 2021–25 NFL regular seasons had the same medians across 2,718 team games. Median passing yards at those checkpoints were 52, 119 and 241 in the simulation and 46, 112 and 226 in the NFL. The reference play totals reconcile to published player-season attempts, completions, yards, interceptions and sacks in all five years. [NFL play-by-play](https://nflreadr.nflverse.com/reference/load_pbp.html) · [NFL player statistics](https://nflreadr.nflverse.com/reference/load_player_stats.html)

For quarterbacks with at least 200 official attempts, the saved-career audit groups seasons by years since the player's archived draft class. Opening players without a known entry year keep their own group. It reports pressures per dropback and sacks per pressure only when all attempts, sacks and scrambles can be accounted for. A spike counts as an official attempt and has no route or pressure opportunity.

The annual defensive report counts individual players reaching 10, 15 and 20 sacks. In the 2021–25 NFL the median season had 17 players with at least 10 sacks and four with at least 15. Over those same five seasons, 19 qualifying rookie QB seasons had 689 sacks on 2,033 charted pressures (33.9%). The simulation and Pro Football Reference chart pressure separately. Compare the individual distributions alongside the league totals. [NFL player statistics](https://nflreadr.nflverse.com/reference/load_player_stats.html) · [Pro Football Reference advanced passing data](https://nflreadr.nflverse.com/reference/load_pfr_advstats.html)

The Windows play-by-play audit tracks one-score fourth-quarter possessions from their first snap at or below 2:00. It records the field position, down, time, each quarterback’s passing line, how the possession ended and the eventual game margin. A club can have two separate chances within the same final two minutes.

A timing check across 1,024 games found 1,446 cases in which the live play had to be over before 2:00 and the next snap came below 2:00. The official clock now stops at 2:00 between plays or at the whistle if the play is still live. Replaying the same fixtures recorded 2,048 regulation warnings, including 385 after a play ran through 2:00. The warning leaves both clubs’ charged timeouts available. Regular-season overtime follows fourth-quarter timing. Playoff overtime uses the corresponding end-of-half periods. [NFL Rule 3, Section 41 and Rule 16](https://operations.nfl.com/rules-officiating/2026-nfl-rulebook)

The featured-game audit reports the elapsed time from pressure to release for throws, checkdowns and throwaways. It separately counts releases at the exact instant pressure arrives. A clock spike has no route read. Iron Harbor’s Hayden Albright finished 2032 with 645 official attempts, one spike and 49 downfield-route throws on 644 eligible attempts. His season card shows the 644-throw sample alongside his official passing line.

The career audit follows each passer with at least 200 attempts through every qualifying season. Each row keeps the number of downfield and short first reads, how often each drew pressure, and the number of throws to downfield routes. A sack, scramble or outlet can follow a downfield first read. The play-by-play check rebuilds read counts and pressure counts from each quarterback's snaps, quarter by quarter. Older saves retain their recorded sample sizes. A partial route chart has no season-wide throw percentage.

For a downfield passing reference, 11.6% of 85,884 identified NFL regulation targets in the 2021–25 regular seasons traveled at least 20 air yards. Mean target depth was 7.79 yards overall and 8.60 on 16,894 fourth-quarter targets by trailing teams. Use official pass attempts with a named receiver and recorded air yards, excluding spikes, sacks and two-point tries. On the Windows build at d97f895, two matched-definition samples from 51 featured games had 48 of 1,064 and 74 of 1,703 targets reach 20 air yards. Fourth-quarter target depth while trailing was 5.36 and 5.05 yards. Track where the route goes, when the quarterback releases, and how much field remains. [nflverse play-by-play data](https://nflreadr.nflverse.com/reference/load_pbp.html)

In 1,024 exhibition games with all 32 clubs, 7.13% of 60,835 regulation targets reached 20 air yards. For trailing teams in the final two minutes starting at least 30 yards from the end zone, the simulation averaged 6.84 air yards on 2,636 targets, with 7.36% reaching 20. The same NFL situation averaged 10.57 air yards on 2,949 targets, with 18.51% reaching 20. This comparison uses pre-snap scores and counts targets by their intended depth, including incompletions. [nflverse play-by-play data](https://nflreadr.nflverse.com/reference/load_pbp.html)

For each completed season, the career audit lists every receiving yardage leader and every other 2,000-yard receiver. Each line includes targets, catch rate and yards per catch. Complete weekly records supply the best game, the number of 100-yard games and the player's share of pass attempts at each club. Where film exists, the report shows first- and second-read windows won and their opportunities, checkdowns, catchable balls and drops. Deep targets include only throws with recorded air yards. A separate distribution covers catch rates, first-read wins and deep target shares for receivers with at least 140 targets.

The Windows build plays two seeded league seasons and reconciles all 544 regular-season games across the offseason and a save reload. Run `python Tools/audit_simulation.py --engine path/to/PersonnelEngine.exe --seed 64511 --seasons 2 --play-by-play` to repeat it. For the GM’s 17 regular-season games each year, the audit rebuilds individual box scores by quarter, including sacks allowed, pressures and snaps. It also counts runs and passes by score margin and game clock. Scrambles and sacks count as called passes. Kneels are excluded from play selection.

Add `--seasons 8` to follow the same players through eight consecutive seasons. Between seasons the test goes through free agency, picks the highest prospect on the public board at each owned draft pick, runs camp and reopens the saved career in Week 1. If the GM loses their job, the test accepts the first offer. Add `--keep-careers DIRECTORY` to keep a playable copy. Repeat `--seed` to test independent leagues. On either platform, `python Tools/audit_simulation.py exported.career` checks an existing save, including paged dynasty files. The audit prints JSON and exits with a failure on contradictory records.

Check football at three scales. Within games, compare scoring by quarter, volume per team and individual peaks. For each season, compare the median and upper tail of player production, role shares and the league leaders. Across a dynasty, inspect career totals and how often a league record changes hands. Use the counts of available fixtures and seasons alongside every distribution. Featured scoring sequences and league-wide regular-season records have different coverage.

Read the same player's carries, catches, kickoff returns and punt returns together. One archived 2044 season gave Walter Chandler 317 carries, 60 receptions, 23 kickoff returns and 30 punt returns. The workload report lists every 300-carry season and the five busiest offensive players who returned kicks or punts each year. Returns without a recorded type in an older save stay unclassified.

Compare quarterback accuracy at the actual target depth. In seed 33781 on revision `d2feb4e`, Channel Bay's Osman Gray completed 483 of 593 passes for 5,621 yards in 2027. All 272 regular-season scores and quarterback box scores matched when replayed from the opener. These percentages use throws to named receivers. A spike or throwaway still counts toward the quarterback's official attempts. The Windows play-by-play audit groups each featured passer's targets by year and depth, and records interceptions and signed yards after the catch. [NFL play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

| Air yards | Gray | Other simulated QBs, same season | NFL, 2021–25 regular seasons |
| --- | ---: | ---: | ---: |
| 10–19 | 83/103 (80.6%) | 2,305/3,085 (74.7%) | 57.0% on 17,842 targets |
| 20+ | 40/55 (72.7%) | 563/934 (60.3%) | 37.2% on 10,054 targets |

The running back age report tracks carries, share of carries, yards per carry and 1,000-yard seasons in each age group. Each qualifying veteran season also names the back. The game ages players when retention begins. The report uses that calendar for current and retired players. Carries from historical backs whose age is unavailable still count toward the league total.

The audit reports league passing efficiency for every completed season and counts carries and targets by position. Individual distributions include QBs with 200 combined pass attempts and sacks, backs with 100 carries, and backs, receivers or tight ends with 60 targets. These groups let a change in pass protection show up in the typical QB's sacks taken as well as the highest single-season total. Historical player seasons without a saved position contribute to league totals and appear under `Unknown` for position counts.

New leagues draw running back ages from the Week 1 active backfield population. Across the 2014–25 NFL regular seasons, 26 of 1,495 opening roster entries at running back, halfback or fullback were age 33 or older on September 1. The median was 25 for both the complete group and the players who led or tied their club in Week 1 touches. Older backs can start wherever their skills win the job. [nflverse weekly rosters](https://nflreadr.nflverse.com/reference/load_rosters_weekly.html) · [nflverse weekly player statistics](https://nflreadr.nflverse.com/reference/load_player_stats.html)

For a fourth-quarter play-calling reference, the 2021–25 NFL regular seasons had 16,731 eligible scrimmage plays by teams with the lead and 25,901 by teams trailing. The respective dropback shares were 40.0% and 76.6%. Count a sack or scramble as a dropback and exclude penalties that nullified the play, kneels, spikes and two-point attempts. Compare by score, clock and down as well as the overall rate. [nflverse play-by-play data](https://nflreadr.nflverse.com/reference/load_pbp.html)

The first 30-season audit matched the weekly and annual player totals across 8,160 games for all 13 checked statistics. It also found a median individual season sack leader of 26 and a 313-sack career. Eight fresh leagues on build 8f08974 credited every sack to an edge rusher or defensive tackle. The 2025 NFL season record was 23 and Bruce Smith recorded 200 in a career. Trace each sack to the rush assignment, the protection and the time to throw. Test the player distribution again after changing those matchups. [NFL season record](https://www.nfl.com/news/browns-de-myles-garrett-reaches-23-sacks-sets-new-nfl-single-season-record) · [Bruce Smith’s career](https://www.profootballhof.com/players/bruce-smith) · [Vikings on pressure assignments](https://www.vikings.com/news/defense-performance-improvement-next-gen-stats-offseason-2025)

A pressure-oriented coordinator can use repeated pressure on a quarterback's downfield first reads when preparing for an opponent. The coach needs at least 20 charted reads at each depth. In the eight-season test, Cole Briggs saw pressure on 97 of 159 downfield first reads and 25 of 216 short first reads. He threw to a downfield route on 72 of 315 attempts. The defense can send another rusher against that tendency at the cost of coverage outside. Pressure counts describe the outcome of the play. Assigning blame to a blocker requires the individual rush matchup. [Eagles film on rush timing and coverage](https://www.philadelphiaeagles.com/news/eagle-eye-jim-schwartz-s-attack-defense-16818150)

A paired late-drive test held the quarterback, protection, coverage and random draw fixed on 1,102 fourth-quarter dropbacks. Each offense trailed by one score with two minutes or less and needed at least 25 more yards to reach the end zone or an estimated field-goal position. Increasing the chance of starting downfield by 12 percentage points produced 97 targets of 20 air yards or more, up from 67. Sacks rose from 65 to 78 and completed pass yards went from 7,470 to 7,441. The experiment measures the individual play. Drive success still depends on the score, remaining clock and where the catch ends.

For the Briggs exhibition, Flint Hills used its saved roster and started him at quarterback. His team played each of ten pressure-oriented opponents 64 times with identical game seeds. Recognizing his first-read pressure pattern raised five-man rushes from 11,269 to 13,108 and sacks from 2,398 to 2,461. Flint Hills won nine fewer games overall, but won eight more against Port Union. These exhibition results describe those personnel matchups.

## Design agreement and implementation

Use the [whole-game design](game-design.md) as the working agreement. Walk through two jobs with the same ownership target and different rosters, then follow a career through a dismissal and a new opening. For each major choice, establish what the GM knows, what the coaches control, what the GM gives up and when they can tell whether it worked.

The agreed GM authority and first-release scope guide implementation. Keep the paper cap ledger, draft board and game recap as test cases for the simulation. Discuss design questions in chat and record decisions in the design.

Treat feedback examples as clues to the decision the GM wants to make. Check the relevant football, game or interface sources, inspect what the simulation records, and try other situations where the same design could succeed or fail. When the evidence favors one approach, implement it and give the reason. When viable choices lead to meaningfully different games, present the options, their tradeoffs and a recommendation in chat before committing to that direction.

The [whole-game review and proposed build order](game-design.md#11-where-the-playable-game-needs-more-work) tracks where the playable career falls short. When reviewing a piece, follow one consequence into another room or season and try a second club where a different decision makes sense. Record unexpected weaknesses even when the initial feedback was about a different feature.

## Playable milestones and how to check them

Keep the current decision within reach. The first office view should show who the club plays and how to advance. An expiring player’s card should put the extension and tag within reach, and an offer should open on the terms the GM can change. Keep the first cap charge and any later shortfall visible. Detailed scouting evidence, longer schedules and full rosters can use disclosure or scrolling. Preserve normal text sizes and full names. At the smallest Windows window, use a shorter player card with the same portrait and key figures. When the GM switches players, start the new file at the top. Test with real players, a short window and larger phone text. [Apple layout guidance](https://developer.apple.com/design/human-interface-guidelines/layout) · [Microsoft responsive design](https://learn.microsoft.com/en-us/windows/apps/design/layout/responsive-design)

A GM who knows a prospect’s name, school, position or projected role should be able to find him from the draft board. Keep position and pinned filters active during a search. Returning from a player file should restore the results. Check this with a prospect near the end of a full class. [Apple search guidance](https://developer.apple.com/design/human-interface-guidelines/searching)

From the draft clock, “Trade this pick” carries the exact pick into a proposal. Show each potential partner’s next pick in this draft, closest first. A club with no picks left can still offer a veteran or future capital. Let the GM inspect or abandon the deal while the clock waits.

From league history, open the regular-season leaders for that year. Selecting a player shows which clubs earned the total. Career totals include the current year once, and tied players share a rank. Keep the same archive available after GM retirement. [NFL season statistics](https://www.nfl.com/stats/player-stats/category/passing-yards/2025/REG/all/passingyards/DESC)

Check game reports at the size where people actually play. In a 6–43 loss, Gulf Landing quarterback Eli Choi finished 16 of 29 for 144 yards with nine sacks. From the box score, the GM should be able to reach his line, select his sacks, and identify who forced the safety. On Windows, measure the clock and player names inside the cells as well as whether the buttons fit. On iPhone, keep team totals, individual lines and charted assignments directly selectable, and retain larger text for people who use it. [Apple scroll view guidance](https://developer.apple.com/design/human-interface-guidelines/scroll-views)

| Piece | Outcome when built | Evidence that it works |
| --- | --- | --- |
| 1. Football behavior | Run a fixed set of downs with fictional players, assignments, matchups and a readable event record. | In repeated paired scenarios, a deep-preferring QB behind a weak line takes more sacks on average than the same QB behind good protection. Hold preference fixed and change accuracy, recognition or separation independently. Verify the expected mechanisms and exceptions. A quick passer still suffers an immediate protection loss. |
| 2. A complete game | Resolve drives, turnovers, field position, special teams, substitutions, clock, penalties, overtime and a final score. | Fast sim and watched play produce identical results from the same starting state and seed. Reconcile the scoring summary and player totals to the recorded plays. Exercise late-game decisions. |
| 3. One GM week on iPhone | Fill a roster vacancy, edit the depth chart, watch the staff deploy those players, inspect snaps and restore the save. | Promote a healthy backup to QB1 and verify he starts. Hold the chart fixed, change the coordinator and check how routes, protection and usage change. Verify the saved order survives a temporary substitution and a reload. Test portrait, large type and VoiceOver along this path. |
| 4. One offseason | Scout a class, make a draft trade, tag or extend an expiring player, bid against rivals and make cuts under the cap. | A scout's report survives draft night. A prospect can join two different depth charts with different paths to playing time. Teams and players can walk away from a deal. Cap charges and traded picks reconcile after a save. |
| 5. A living league | Complete a regular season and playoffs with rival transactions, injuries, player growth and staff changes, then start the next year. | Simulate many careers, including at least 30 consecutive seasons in one save. Check schedule balance, valid rosters, draft supply, cap solvency, plausible stat distributions and team turnover at the top. |
| 6. Dynasty and release | Add job mobility, history, retirement, onboarding and distribution. Give testers a build that supports a whole career. | A tester finishes an offseason without guidance, can name a player whose style changed a roster decision and can recover a saved career after updating the app. |

Each piece ends at a point where a football decision can be inspected. If a later piece exposes a bad assumption, record the design change alongside the implementation.

## How to test the football claim

Set up copies of the same offense and defense. Give two QBs equal ability and different willingness to wait for a vertical window. Cross that with two levels of protection. Repeat the four scenarios against the same sequence of coverages and rush opportunities. Keep throw accuracy, receiver skill and play calling fixed for this comparison.

Track deep looks per dropback, deep attempts per pass, early pressures per dropback, sacks per pressure, first downs, turnovers and gains of 20 or more yards. Count a sack in the dropback denominator. Save plays in which better protection changed what the quarterback could attempt. Stronger protection should let the deep passer access more late windows. Changing only his placement should affect the value of those throws. A QB who senses pressure and finds an outlet should soften the sack cost.

Repeat with a weak receiving corps and a defense that caps vertical routes. A deep style should have recognizable upside and downside across matchups. Blind playtests should ask which choice the player would make next and which observed plays led them there. Numbers and outcomes for tuning come from design review and playtesting.

### Matched passing and valuation checks

Across 8,192 identical sequences per scenario, the same quarterback faced a disguised coverage from a spread offense. The defense, receiver, quarterback skills and other tendencies stayed constant. The percentages below use all dropbacks. These are controlled play tests with deliberately different protection grades.

| Downfield preference | Protection | Sacks | Gains of 20+ yards |
| --- | ---: | ---: | ---: |
| Low | 49 | 15.2% | 4.6% |
| High | 49 | 18.8% | 7.4% |
| Low | 88 | 1.7% | 7.7% |
| High | 88 | 4.4% | 14.5% |

A separate Pacific Point valuation exercise held the prospective club, player age, identity and 92 overall grade constant within each position. The figures are that club's annual salary estimates before medical history and comparable contracts enter the negotiation. Each row compares two versions of the same player's film.

| Player evidence held constant | Difference on film | Annual estimates |
| --- | --- | ---: |
| WR with 60 catches, 100 targets and 700 yards | Open on 55 of 140 first reads, 12 drops on 83 catchable targets → open on 90, 3 drops on 67 catchable targets | $30.05M → $36.85M |
| CB charged with 25 catches on 50 targets | Allowed an open receiver on 70 of 120 primary reads → 30 of 120 | $21.4M → $30.5M |
| OT in 200 charted protection matchups | Charged with 52 pressures → 12 pressures | $33.25M → $41.8M |

One tuning question remains for human playtests. Can a GM read the player card, identify the evidence behind a price difference and decide whether the player is worth the premium in this offense or defense?

## Paper checks for hiring and free agency

- **Vacancies.** Generate three plausible playoff mandates, then inspect each club's recent record, pick ledger, staff and cap. Check whether a player can argue for different first moves within the same owner mandate. Repeat with a rebuild that already owes picks.
- **Coaches.** Give two coaches who both prefer vertical passing the same QB, line and defense. One keeps the tight end in protection and the other releases him as an outlet. Trace the rush, available targets and quarterback decision. Then injure the starting tackle and compare how each staff responds.
- **Valuation.** Compare two similarly graded receivers with the same yardage decline. One lost catchable targets after a QB change, the other lost separation on a stable offense. Compare bids, guarantee size and the evidence behind the difference. Repeat with a productive lower-graded receiver and a tiny sample of routes.
- **Market and player choice.** Keep the receiver and his evidence fixed. Remove a rival bidder, then remove the best replacement instead. Compare the offers that actually materialize. Give the same offers to a young receiver seeking another payday and an older one prioritizing guarantees. The selection and explanation should fit the player's circumstances.
- **Contract accounting.** Walk through the same three-year contract with each loading choice, then release or trade the player after year one. Reconcile guarantees and both teams' cap previews. Walk a tagged player through extension and deadline outcomes.

## One offseason at Cypress City

The Kings owned six picks in 2027. Their first was 48th overall. The second tackle on their depth chart carried a staff grade of 63. Three returning safeties graded 61–62. In free agency, safety Micah Marshall had allowed 34 open windows against 37.4 expected on 60 comparable first reads. Harold Dixon’s 451 snaps included 412 on special teams. The Kings signed Marshall for two years at $8.75M per season.

With the 48th pick, the Kings selected tackle Mateo Cobb. His 114 isolated college pass sets narrowed the staff’s initial 78–99 projection to 70–86 as a pass protector. At 80 they chose safety Micah Gao. His zone study covered 30 snaps and put his play recognition at 52–72. Malachi Cross graded 40–62 on that skill, despite winning more of his college zone assignments.

The GM moved Cobb to OT2 and Gao to S2. In the rookie season, Cobb allowed 10 pressures on 212 charted blocks against 22.4 expected. Gao logged 44 charted coverage assignments. In the following spring, the staff reported gains in pressure recognition for Cobb and play recognition for Gao. Both reports retained the original draft grades. This career was played through the Windows engine using the reports and decisions exposed to the GM.

## Playtest builds and device checks

Run parallel playtests in different parts of the career. Keep the seed, club, player and decision for any surprising outcome. Replay the same situation after a change and rotate the next pass into other parts of the game. Development continues while independent GM and physical iPhone feedback is pending.

On the job board, check that all three clubs can be compared before the first swipe on a standard-size phone. During an interview, the accept button should remain accessible while the GM reads further down. At larger text sizes, allow the list to grow. [Apple list guidance](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables)

The Windows build packages the desktop app, engine and redistributable libraries on one runner. A second runner downloads the same ZIP, verifies its digest, plays through the offseason and reopens the saved career. An ordinary update should resume at the exact decision. If the primary file is damaged, report the club and period recovered from the backup. If its version is newer than the reader supports, preserve both files and ask the player to update. [Windows playtest](https://github.com/MPags02/sunday-personnel/actions/workflows/windows.yml)

Use Swift for the football and league rules, with a SwiftUI iPhone interface. Keep game rules independent of the interface so a Mac can run large season simulations. Reproducible seeds, versioned saves and a common event log let the team reproduce a reported sequence of plays. The public repository holds source, original design material and fictional test data.

The Mac build tests the football rules, advances a dynasty for 30 seasons, opens a save made by an earlier version and produces an installable Simulator app. It also compiles an unsigned device archive. Download the Simulator app from a successful run. [Check game](https://github.com/MPags02/sunday-personnel/actions/workflows/check.yml)

The iPhone Simulator playtest hires a GM, promotes a backup, checks the saved depth chart after relaunch and takes a club through the offseason. Its artifacts include the scouting report, draft board and box score as they appeared on the phone. [Play on iPhone](https://github.com/MPags02/sunday-personnel/actions/workflows/iphone.yml)

For the human playtest, have a GM finish one offseason unaided and identify a player whose style changed a roster decision. On a physical iPhone, verify touch, VoiceOver and save/resume. The project uses the bundle identifier `com.mpags02.SundayPersonnel`. The owner can select their Apple Developer team in Xcode to sign the device build and distribute a beta through TestFlight. [Running on a simulator or device](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) · [TestFlight](https://developer.apple.com/testflight/)
