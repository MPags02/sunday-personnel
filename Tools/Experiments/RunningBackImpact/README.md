# Running back impact on club rushing

The comparison uses 115,614 designed carries by NFL backs in 2016–25. Across ten seasons the root-mean-square club standard deviation is 0.441 yards per carry. It falls to 0.289 after estimating game-to-game sampling variance and is 0.340 after also adjusting for down, distance and field position. The paired simulator replay applies the same correction and measures 0.637 on the development calendars and 0.751 on the independent calendars before altering any back attributes. [NFL results and input hashes](nfl-results.json) · [Issue #314](https://github.com/MPags02/sunday-personnel/issues/314)

| NFL season | Back carries | Yards per carry | Observed club SD | Game sampling SD | Remaining club SD | Adjusted remaining club SD |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2016 | 11,462 | 4.157 | 0.467 | 0.338 | 0.323 | 0.357 |
| 2017 | 11,758 | 4.017 | 0.395 | 0.330 | 0.218 | 0.280 |
| 2018 | 10,956 | 4.351 | 0.423 | 0.365 | 0.213 | 0.296 |
| 2019 | 11,198 | 4.259 | 0.490 | 0.357 | 0.336 | 0.385 |
| 2020 | 11,145 | 4.381 | 0.415 | 0.351 | 0.222 | 0.237 |
| 2021 | 11,840 | 4.251 | 0.446 | 0.290 | 0.339 | 0.401 |
| 2022 | 11,828 | 4.397 | 0.362 | 0.342 | 0.119 | 0.180 |
| 2023 | 11,729 | 4.145 | 0.474 | 0.313 | 0.356 | 0.412 |
| 2024 | 11,832 | 4.360 | 0.476 | 0.298 | 0.371 | 0.420 |
| 2025 | 11,866 | 4.347 | 0.445 | 0.342 | 0.285 | 0.344 |

Among 31 qualifying acquisitions, a one-yard advantage in the incoming back's prior yards per carry corresponded to a 0.24-yard improvement in his new club's yards per carry. The adjusted estimate was 0.25 yards with a 95% club-resampled interval from +0.03 to +0.45. The estimates at the 80- and 150-carry cutoffs were 0.26 and 0.32. The 27 moves through 2024 gave +0.29, and the four 2025 moves alone gave −0.06. The 129 same-lead transitions had a 0.57-yard standard deviation in adjusted club change. Concurrent changes in line personnel, opponents, scheme and player health affect these estimates. The transfer slope describes the historical association and the club-season spread supplies the simulator calibration target.

## Reproduce the NFL comparison

Place the regular-season files `play_by_play_YEAR.csv.gz` and the roster files `roster_YEAR.csv` in their respective input directories. The study joins a rusher to the seasonal roster by franchise and player ID, with a league lookup for unique roster positions. It includes RB, FB and HB and excludes scrambles, kneels, lateral split carries, aborted snaps, conversion tries and plays marked `no_play`. The 2024 input has 14,687 regular-season rush flags, matching the league count. One of those flags is a Houston fake punt also marked `no_play`. The play is excluded from the designed carry comparison. [nflverse play by play](https://nflreadr.nflverse.com/reference/load_pbp.html) · [nflverse rosters](https://nflreadr.nflverse.com/reference/load_rosters.html) · [NFL Record & Fact Book](https://static.clubs.nfl.com/image/upload/saints/bvaqvsl0fwdhlxu6wnw2.pdf#page=278)

```sh
python3 Tools/Experiments/RunningBackImpact/nfl.py PBP_DIRECTORY ROSTER_DIRECTORY nfl-results.json
```

Each regular-season carry's adjusted yards subtract the mean from other clubs that year in the same down, yards-to-go bucket and field zone. Bins with fewer than 32 other clubs' carries use the overall season mean. For each club, the game-level residuals from its season YPC estimate its sampling variance. The remaining club variance is the observed variance less the mean sampling variance, floored at zero.

An acquisition qualifies when the new lead back played for a single other club in the prior season and led his new club in carries this season. The newcomer on both clubs and the outgoing lead in the prior season must each meet the carry cutoff. The predictor is the newcomer's prior YPC minus the outgoing back's prior YPC. The outcome is the destination club's season-over-season change in YPC. The adjustment uses the same calculation on situational residuals. The bootstrap resamples destination clubs with replacement.

## Paired simulator replay

The replay matches opening clubs, the complete 272-game regular-season schedule and each fixture's random seed across three arms. One arm uses the opening rosters. The other two move every back halfway toward the calendar's league mean in power alone or in power, speed and awareness together. Each game starts with the same roster availability. The replay retains backs' designed handoffs, including read-option gives and carries with a fumble. It counts points for both clubs and uses the NFL report's down, distance, field-position and game-sampling adjustments. Opening roster attributes can also affect playing time and related game decisions, so the replay measures the total effect of each attribute intervention.

Compile against a testing-enabled PersonnelCore with a fresh absolute scratch directory so the objects come from the recorded engine revision. The 31401–31403 calendars are for development and 31411–31413 are the independent comparison.

```sh
study=Tools/Experiments/RunningBackImpact
scratch=/absolute/path/to/back-study
swift build -c release --target PersonnelCore --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$bin/Modules" "$study/main.swift" "$bin"/PersonnelCore.build/*.swift.o -o "$scratch/back-impact"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/back-impact" 31401 31402 31403 31411 31412 31413 \
    > "$scratch/carries.csv" 2> "$scratch/scores.csv"
python3 "$study/simulation.py" ENGINE_REVISION "$scratch/carries.csv" "$scratch/scores.csv" replay-results.json
```

### Results on the public engine

The release build from `c0100fe0` completed 4,896 games across six calendars and three arms. The first calendar reproduced byte for byte in a separate run. Clubs replayed exactly the same games, and the source for the core is identical at public `8e4aba50`. The club standard deviations below combine the three season variances in each cohort before taking the square root. Yards per carry and points per game give every season equal weight. [Full per-calendar results](replay-results.json)

| Cohort | Back traits | Yards per carry | Raw remaining club SD | Adjusted remaining club SD | Points per club-game | Yards after charted contact |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Development | Opening | 4.238 | 0.637 | 0.683 | 20.754 | 2.737 |
| Development | Half power differences | 4.184 | 0.521 | 0.555 | 20.805 | 2.660 |
| Development | Half power, speed and awareness differences | 4.030 | 0.460 | 0.500 | 20.064 | 2.610 |
| Independent | Opening | 4.304 | 0.751 | 0.811 | 20.261 | 2.714 |
| Independent | Half power differences | 4.207 | 0.593 | 0.638 | 20.162 | 2.618 |
| Independent | Half power, speed and awareness differences | 4.122 | 0.542 | 0.572 | 20.061 | 2.605 |

Halving back power differences reduced the raw remaining spread in all six calendars and changed scoring by about a tenth of a point per club-game or less in both cohorts. Compressing all three attributes narrowed the spread further, while reducing average yards per carry and dropping development scoring by 0.69 points per club-game. Both interventions left a wider spread than the NFL's 0.289 raw and 0.340 adjusted values. The contact measurements describe plays with a charted first contact. These whole-roster interventions support testing how power turns into yards during contact. Adding a general rating compression would also affect roster decisions, run recognition and open-field speed.

### Strength through a held wrap

The second comparison replayed the same 4,896 games per engine with the projected #247 and #29 changes. Control `137e25ae` applies Claude's `1429f212` and `3347b72d` on the study's public-engine base. Local trial `08ab357d` uses `powerAdvantage / (1 + abs(powerAdvantage) / 24)` in `LinebackerRunFit.carryThroughContact`. This reduces the additional travel caused by large strength mismatches during a wrap. The same fixtures, random seeds and roster arms ran against both versions. [Control and trial results](contact-results.json)

| Opening rosters | Raw club spread | Adjusted club spread | Yards per carry | Points per club-game |
| --- | ---: | ---: | ---: | ---: |
| Development control | 0.671 | 0.708 | 3.954 | 20.188 |
| Development trial | 0.634 | 0.676 | 3.944 | 20.233 |
| Independent control | 0.721 | 0.772 | 4.069 | 19.926 |
| Independent trial | 0.683 | 0.729 | 4.032 | 19.792 |

The trial reduced the raw spread by about 5% in both cohorts. The independent result remained more than twice the NFL's 0.289 raw spread. In the control, yards after charted contact contributed 38% of the sampling-corrected variance in development and 41% on the independent calendars. Yards before charted contact contributed 29% and 24%, and carries without a charted contact contributed 33% and 36%. The stage estimates sum to the total variance because they use each stage's covariance with total YPC, with the same game-cluster correction applied to each covariance. These totals include both player and club effects. Carries without a contact mark include several outcomes and warrant a separate look at run paths before assigning a mechanism.

### Current public engine wrap comparison

The current hosted replay keeps the original schedules, seeds, roster arms and variance analysis. It compares public source with the same bounded strength contribution on both current wrap-distance formulas. Both engines must clear the unchanged pressure and focused run checks before the replay. Additional columns distinguish held and escaped tackles with and without a charted spot. The report tracks the bottom quartile of rushing clubs, clubs at or below 3 YPC, 20-yard gains and club scoring.
