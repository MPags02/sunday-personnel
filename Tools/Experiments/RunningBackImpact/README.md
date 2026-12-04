# Running back impact on club rushing

The first comparison uses 47,255 designed carries by NFL backs in 2022–25. The standard deviation of club yards per carry ranges from 0.36 to 0.48 across these four years. After accounting for game-to-game sampling variation, it ranges from 0.12 to 0.37. The earlier Sunday Personnel study found 0.71 observed and approximately 0.64 after correcting for carry-level sampling variation across six simulated seasons. A matched simulator replay will use the same game-level correction as the NFL comparison. [NFL results and input hashes](nfl-results.json) · [Issue #314](https://github.com/MPags02/sunday-personnel/issues/314)

| NFL season | Back carries | Yards per carry | Observed club SD | Game sampling SD | Remaining club SD | Adjusted remaining club SD |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2022 | 11,828 | 4.397 | 0.362 | 0.342 | 0.119 | 0.180 |
| 2023 | 11,729 | 4.145 | 0.474 | 0.313 | 0.356 | 0.412 |
| 2024 | 11,832 | 4.360 | 0.476 | 0.298 | 0.371 | 0.420 |
| 2025 | 11,866 | 4.347 | 0.445 | 0.342 | 0.285 | 0.344 |

Among 16 qualifying acquisitions, a one-yard advantage in the incoming back's prior yards per carry corresponded to a 0.17-yard improvement in his new club's yards per carry. After adjustment for down, distance and field position, the estimate was 0.10 yards with a 95% club-resampled interval from −0.49 to +0.40. The point estimates were 0.08 and 0.14 at the 80- and 150-carry cutoffs. The four 2025 moves alone gave −0.06. The 43 same-lead transitions had a 0.60-yard standard deviation in adjusted club change. The sample is too small to set a rating coefficient from the transfer slope, and concurrent changes in line personnel, opponents, scheme and player health affect these estimates.

## Reproduce the NFL comparison

Place the regular-season files `play_by_play_YEAR.csv.gz` and the roster files `roster_YEAR.csv` in their respective input directories. The study joins a rusher to the seasonal roster by franchise and player ID, with a league lookup for unique roster positions. It includes RB, FB and HB and excludes scrambles, kneels, lateral split carries, aborted snaps, conversion tries and plays marked `no_play`. The 2024 input has 14,687 regular-season rush flags, matching the league count. One of those flags is a Houston fake punt also marked `no_play`. The play is excluded from the designed carry comparison. [nflverse play by play](https://nflreadr.nflverse.com/reference/load_pbp.html) · [nflverse rosters](https://nflreadr.nflverse.com/reference/load_rosters.html) · [NFL Record & Fact Book](https://static.clubs.nfl.com/image/upload/saints/bvaqvsl0fwdhlxu6wnw2.pdf#page=278)

```sh
python3 Tools/Experiments/RunningBackImpact/nfl.py PBP_DIRECTORY ROSTER_DIRECTORY nfl-results.json --first-season 2022
```

Each regular-season carry's adjusted yards subtract the mean from other clubs that year in the same down, yards-to-go bucket and field zone. Bins with fewer than 32 other clubs' carries use the overall season mean. For each club, the game-level residuals from its season YPC estimate its sampling variance. The remaining club variance is the observed variance less the mean sampling variance, floored at zero.

An acquisition qualifies when the new lead back played for a single other club in the prior season and led his new club in carries this season. The newcomer on both clubs and the outgoing lead in the prior season must each meet the carry cutoff. The predictor is the newcomer's prior YPC minus the outgoing back's prior YPC. The outcome is the destination club's season-over-season change in YPC. The adjustment uses the same calculation on situational residuals. The bootstrap resamples destination clubs with replacement.
