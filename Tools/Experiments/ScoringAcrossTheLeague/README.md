# Where regular-season scoring falls short

Twenty-four new leagues on the public game at `d520db8` averaged 19.49 points per club per game. The four completed NFL seasons from 2022 through 2025 averaged 21.77 to 23.01. In the game, 51 of 768 club seasons finished below 200 points. The lowest NFL club total across those four seasons was 236. [Full results](league-and-drive-results.json) · [NFL team totals and sources](nfl-regular-seasons.json)

| Per club per game | Public starting game | Six personnel changes | 2024 NFL |
| --- | ---: | ---: | ---: |
| Points | 19.49 | 19.37 | 22.91 |
| Passing TD | 1.28 | 1.27 | 1.49 |
| Rushing TD | 0.72 | 0.71 | 0.94 |
| Made field goals | 1.67 | 1.66 | 1.72 |
| Punts | 4.81 | 4.84 | 3.74 |
| Sacks taken | 2.33 | 2.32 | 2.42 |
| Rush attempts | 26.90 | 26.90 | 27.00 |

The strongest discrepancy is the frequency of touchdowns and punts. The public game's passing and rushing touchdown deficits together account for about 2.54 points of the 3.42-point gap before tries. In 408 featured games, 4,210 possessions ended in punts and 1,540 in offensive touchdowns. Among 2,330 possessions with a recorded play from the opponent's 20 or closer, including kicks and penalties, 1,270 finished with an offensive touchdown. The possession counts cover both sides of the job holder’s games. The team totals cover every club and every game.

Each source plays 24 identical starting jobs without intervention. The first seed is 812471, the interval is 157, and the interview cycles from first through third. Team statistics follow the club credited with the play, including players who change teams. The drive observer closes a possession at a score, kick, lost turnover, failed fourth down, side change, halftime, or the start of overtime. The red-zone sample requires a snap from inside the 20 or exactly on it. A long scoring play can finish a possession before it qualifies. A punt that is muffed still ends the kicking offense’s drive.

Compile `main.swift` separately against a testing-enabled PersonnelCore from `d520db8` and `0c9d070`. Use the resulting executables as shown below. The table uses the ordinary opening-day roster generation, 272 final scores per league, and 17 games per selected club.

```text
public-scoring.exe 24 812471 public.json
personnel-changes-scoring.exe 24 812471 personnel-changes.json
python nfl.py nfl-regular-seasons.json
python compare.py public.json personnel-changes.json nfl-regular-seasons.json league-and-drive-results.json
```

## Current engine comparison

The current observer keeps the original opening-career procedure and the original 24 seeds. A second cohort starts at 912471 and uses the same interval of 157 and the same cycling of jobs. League scores count all clubs from the final schedule. Drive and down counts come from both offenses in the 17 featured games of each league.

Opening offense quartiles rank each simulated league's clubs using their own staff grades for the 11 listed starters before Week 1. A club stays in its opening quartile for the full season. The featured offense rows count early-down yards, gains of at least 20, opening field position, and third- and fourth-down attempts and conversions. The new red-zone measure counts a drive only after an offensive scrimmage snap at the opponent's 20 or closer. The older position-based count is retained for the historical comparison and can include a kick or penalty.

Build the observer against the testing-enabled core. Use an absolute scratch path outside the checkout.

```sh
study=Tools/Experiments/ScoringAcrossTheLeague
scratch=/absolute/path/to/scoring-study-scratch
swift build -c release --target PersonnelCore --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$bin/Modules" "$study/main.swift" \
    "$bin"/PersonnelCore.build/*.swift.o -o "$scratch/scoring-across-the-league"
export SWIFT_DETERMINISTIC_HASHING=1
"$scratch/scoring-across-the-league" 24 812471 "$scratch/matched.json"
"$scratch/scoring-across-the-league" 24 912471 "$scratch/held-out.json"
python3 "$study/current.py" ENGINE_REVISION OBSERVER_REVISION \
    "$scratch/matched.json" "$scratch/held-out.json" "$scratch/current.json"
```

### Measured current baseline

Public engine `adff67d0` completed both 24-calendar cohorts. The first matched calendar reproduced exactly. The report reconciles 6,528 games, 768 club seasons and 408 featured games per cohort. [Current results and the lowest scoring clubs](current-league-and-drive-results.json)

| Cohort | Points per club-game | Passing TD | Rushing TD | Punts | Club seasons below 200 | Lowest club points |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Historical game, original seeds | 19.49 | 1.28 | 0.72 | 4.81 | 51 | 96 |
| Current game, original seeds | 20.28 | 1.38 | 0.74 | 4.31 | 37 | 102 |
| Current game, independent seeds | 20.39 | 1.40 | 0.75 | 4.31 | 50 | 74 |
| 2024 NFL | 22.91 | 1.49 | 0.94 | 3.74 | 0 | 258 |

The NFL tallies use the same official league totals as the archive. The lowest season across its four NFL seasons was 236 points. [2024 NFL standings](https://www.nfl.com/standings/league/2024/REG) and [2023 NFL standings](https://www.nfl.com/standings/league/2023/REG)

| Cohort and opening quartile | Points per club-game | Featured offense games | Drives starting at own 20 or deeper | Early-down yards per snap | Red-zone drives per game | Third-down conversion |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Original, lowest | 15.88 | 273 | 30.1% | 4.48 | 2.24 | 33.2% |
| Original, highest | 24.97 | 98 | 30.2% | 5.67 | 3.42 | 44.3% |
| Independent, lowest | 16.01 | 218 | 30.5% | 4.49 | 2.35 | 36.0% |
| Independent, highest | 25.20 | 186 | 27.8% | 5.89 | 3.63 | 44.7% |

The lowest opening quartile accounted for 74 of 87 sub-200 seasons. In both cohorts it started deep at a similar rate to the highest quartile and had fewer red-zone drives, more third-and-longs, and fewer third-down conversions. These are opening roster groups with different staff and opponents. The report identifies individual low clubs for a replay against the same opponents, where changing one unit at a time can separate the personnel effect from the schedule.

### Matched unit changes on four low-scoring schedules

Public engine `adff67d0` replayed the two lowest-scoring clubs in each cohort. Each arm used the original 17 scheduled opponents and the same eight game seeds per opponent. The opening rosters reset before each game, so this compares lineup effects with identical opening availability. The donor for each club ran the same offense, was absent from its schedule, and had the eligible opening lineup closest to the league median. Each arm has 544 games across the four clubs. [Per-club counts and aggregate results](matched-unit-results.json)

| Change to the original club | Points per game | Early-down yards per snap | Red-zone drives per game | Third-down conversion | Punts per game |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 7.27 | 3.33 | 1.12 | 23.9% | 6.86 |
| Offensive line | 8.90 | 3.66 | 1.32 | 27.5% | 6.33 |
| Running backs | 10.26 | 3.79 | 1.47 | 27.4% | 6.11 |
| Quarterbacks | 9.51 | 3.83 | 1.44 | 28.6% | 6.28 |
| Wide receivers and tight ends | 9.42 | 3.76 | 1.42 | 26.3% | 6.50 |
| Whole offense | 17.38 | 5.00 | 2.61 | 37.3% | 4.65 |
| Staff plan | 7.23 | 3.26 | 1.06 | 24.9% | 6.89 |

Quarterbacks had the largest individual effect in Tidewater. The line had the largest effect in Redwood City, and backs had the largest effect in Lake City and Laurel City. The complete offense improved early-down gains and red-zone access in all four cases. Each swap uses a whole position group's depth chart, so the differences measure these lineup changes in context, including the effect of different reserves. The fixed-opening study complements the full-season results, which carry injuries and roster changes across games.

Use the same compiled observer and reproducible settings as above.

```sh
"$scratch/scoring-across-the-league" --unit-control 812471 0 0 "$scratch/lake-city.json"
"$scratch/scoring-across-the-league" --unit-control 813884 0 26 "$scratch/tidewater.json"
"$scratch/scoring-across-the-league" --unit-control 912942 0 30 "$scratch/redwood-city.json"
"$scratch/scoring-across-the-league" --unit-control 914355 0 27 "$scratch/laurel-city.json"
```

### After in-season development landed

The same 48 leagues replayed on public `af575895`, which added in-season ratings changes from #268. The first calendar reproduced exactly. Each group still measured 6,528 games and 768 team-seasons. [Reconciled release results](ratings-release-results.json)

| Result | Original seeds before / after | Independent seeds before / after |
| --- | ---: | ---: |
| Points per club-game | 20.28 / 20.41 | 20.39 / 20.49 |
| Punt attempts per club-game | 4.31 / 4.29 | 4.31 / 4.28 |
| Team-seasons below 236 points | 90 / 81 | 98 / 85 |
| Team-seasons below 200 points | 37 / 42 | 50 / 45 |
| Lowest team-season points | 102 / 88 | 74 / 76 |

League scoring rose by roughly a tenth of a point per club-game in both groups. The count below 236 fell by 22 across both groups, and the count below 200 stayed at 87. The original-seed Tidewater roster moved from 107 to 88 points, while Lake City moved from 102 to 122. The release leaves a material lower-tail gap against the 2022–25 NFL seasons. [NFL standings](https://www.nfl.com/standings/league/2023/REG)

### After underneath defenders began rallying to short catches

The same cohorts replayed on public `84cdb812`, which gives a free underneath defender a chance to reach an open short catch. The first calendar repeated exactly. [Reconciled short-pursuit replay](short-pursuit-results.json)

| Result | Original seeds before / after | Independent seeds before / after |
| --- | ---: | ---: |
| Points per club-game | 20.41 / 20.36 | 20.49 / 20.28 |
| Punts per club-game | 4.29 / 4.34 | 4.28 / 4.31 |
| Team-seasons below 200 points | 42 / 32 | 45 / 44 |
| Team-seasons below 236 points | 81 / 82 | 85 / 90 |
| Lowest team-season points | 88 / 112 | 76 / 100 |
| Drives inside the 20 per featured game for the lowest opening quartile | 2.26 / 2.15 | 2.31 / 2.08 |

The two lowest club totals rose by 24 points each. Across both sets of leagues the count below 200 fell from 87 to 76, while the count below 236 rose from 166 to 172. The change increased punts and lowered league scoring in both cohorts. The weakest opening offenses reached the red zone less often.

### What accounts for the touchdown gap between stronger and weaker offenses

The number of drives with a red-zone snap was the largest component of the touchdown gap in both cohorts on all three engine revisions. After the short-pursuit release, the bottom opening quartile had 2.15 and 2.08 red-zone drives per featured game, and the top quartile had 3.64 and 3.48. The bottom quartile converted 53.8% and 50.9% of those drives into touchdowns, compared with 62.5% and 68.8% for the top quartile. The share of drives starting at the own 20 or deeper differed by about one percentage point or less in both cohorts. Third-and-7 or longer accounted for 54.9% and 51.5% of the bottom quartile's charted third-down snaps, compared with 46.2% and 47.0% for the top quartile.

| Engine and comparison | Additional offensive TD per featured game | From red-zone drive frequency | From TD conversion on those drives | From drives without a red-zone snap |
| --- | ---: | ---: | ---: | ---: |
| Initial baseline, original seeds | 1.268 | 0.681 | 0.205 | 0.382 |
| Initial baseline, independent seeds | 1.383 | 0.740 | 0.367 | 0.276 |
| In-season development, original seeds | 1.213 | 0.707 | 0.151 | 0.355 |
| In-season development, independent seeds | 1.333 | 0.582 | 0.326 | 0.426 |
| Short pursuit, original seeds | 1.553 | 0.870 | 0.252 | 0.431 |
| Short pursuit, independent seeds | 1.643 | 0.839 | 0.499 | 0.304 |
| Matched whole-offense swap | 1.239 | 0.672 | 0.394 | 0.173 |

The matched swap uses 544 games per arm on the four low-scoring schedules. With the opponents, game seeds and original staff held fixed, the donor offense raised red-zone drives from 1.12 to 2.61 per game and converted 55.6% of them, up from 34.5%. Reaching the red zone more often accounts for 54% of the replay's touchdown gain. The charts support comparing early-down gains and red-zone entry after each gameplay release. The published NFL totals benchmark league-wide scoring, touchdowns and punts.

To reproduce the split, use each quartile's `featuredOffense` in the three cohort reports above. Sum the four cases' `flow` counts separately for the original and whole-offense arms in [the matched unit report](matched-unit-results.json). Divide `redZonePossessions` by `games` for drive frequency and `redZoneTouchdowns` by `redZonePossessions` for conversion. Multiply the change in frequency by the mean conversion rate of the two groups. Multiply the change in conversion by the mean drive frequency. The third component is the change in `(touchdowns - redZoneTouchdowns) / games`. These components add to the change in touchdowns per game before rounding. The quartile and unit counts require a scrimmage snap at or inside the opponent's 20. The legacy `possessionsWithASnapInsideOpponent20` field uses the broader recorded-spot rule.

### NFL drive comparison

The companion NFL chart covers every regular-season game from 2022 through 2025. It groups plays by game, nflverse's corrected drive identifier and the possession team. Starting position uses the first recorded scrimmage play, punt, field goal or penalty with a field position. A red-zone drive requires a scrimmage snap at the opponent's 20 or closer. Third-down rates count charted scrimmage snaps and credit the resulting first down or offensive touchdown. Kickoffs, extra points, two-point attempts and no-play penalties are outside the scrimmage sample. The two game cohorts above chart both offenses in the featured games of each calendar.

The script reads four existing compressed files, reconciles game and point totals against the official standings, and checks 2024 passing and rushing touchdowns against the official totals. The report records the source hashes. [nflverse play-by-play files](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

The four seasons cover 1,087 NFL games and reconcile all 48,685 points. The 2024 file reconciles 809 passing and 511 rushing touchdowns. The simulation columns use the two featured-game cohorts on `84cdb812`, with 816 club-games each. [NFL drive counts and source digests](nfl-drive-results.json) · [Simulation counts](short-pursuit-results.json)

| Measure | NFL 2022–25 | Game, original seeds | Game, independent seeds |
| --- | ---: | ---: | ---: |
| Drives starting at own 20 or deeper | 24.9% | 28.5% | 29.1% |
| Yards per first- or second-down snap | 5.40 | 5.06 | 5.19 |
| Third-down snaps with 7 or more yards to go | 46.6% | 50.7% | 49.1% |
| Third-down conversion per charted snap | 38.8% | 37.7% | 38.0% |
| Drives with a red-zone snap per club-game | 3.20 | 2.82 | 2.75 |
| TDs per drive with a red-zone snap | 56.8% | 59.2% | 58.5% |
| TDs on drives without a red-zone snap per club-game | 0.53 | 0.40 | 0.39 |
| Total offensive TDs per club-game | 2.35 | 2.07 | 2.00 |

Both game cohorts started more drives deep and faced more third-and-longs. They recorded 0.38 and 0.45 fewer red-zone trips per club-game while converting a slightly larger share of those trips. Fewer red-zone entries and fewer touchdowns on other drives account for the offensive touchdown gap in these samples. The next released-engine replay can check how much of the gap remains after the queued gameplay changes.

#### Third-down distance and conversion

The NFL faced a more favorable third-down distance mix than either game cohort. That mix accounted for 1.77 and 1.41 percentage points of NFL advantage. Conversion within the same distance bands favored the game by about 0.6 points. Within the game, the stronger opening quartile converted more often across the bands, which accounted for most of its advantage over the weaker quartile. The matched offense swap showed the same pattern while holding opponents and opening conditions fixed.

| Comparison | Attempts in the two groups | Overall conversion gap | Distance mix | Conversion within distance bands |
| --- | ---: | ---: | ---: | ---: |
| NFL versus original game seeds | 27,943 / 10,623 | +1.12 | +1.77 | −0.66 |
| NFL versus independent game seeds | 27,943 / 10,326 | +0.80 | +1.41 | −0.62 |
| Highest versus lowest game quartile, original seeds | 1,240 / 3,587 | +11.47 | +3.04 | +8.43 |
| Highest versus lowest game quartile, independent seeds | 2,275 / 2,781 | +12.66 | +2.13 | +10.54 |
| Donor offense versus original roster, matched games | 6,816 / 7,157 | +13.39 | +4.12 | +9.26 |

All gaps are percentage points in favor of the first group when positive. The five distance bands are one yard or less, two to three, four to six, seven to ten, and eleven or more. Within each band, multiply the difference in attempt share by the mean of the groups' conversion rates for the distance component. Multiply the difference in conversion rates by the mean of the groups' attempt shares for the conversion component. The two sums reconcile to the observed conversion gap before rounding. [NFL drive counts](nfl-drive-results.json) · [Game counts after short pursuit](short-pursuit-results.json) · [Matched offense swaps](matched-unit-results.json)

```sh
python3 Tools/Experiments/ScoringAcrossTheLeague/nfl_drives.py /path/to/compressed-inputs nfl-drive-results.json
```
