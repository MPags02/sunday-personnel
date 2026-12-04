# League sack rates across career seasons

The observer follows every regular-season game in each career. It reports sacks taken per pass attempt plus sack, and reconciles the totals against the 272 archived game totals. Defensive sack credits are counted separately so changes in how defenders share credit can be distinguished from changes in how often the offense takes a sack. The 2024 NFL benchmark on the same denominator is 6.87%, from 1,314 sacks and 17,811 pass attempts. [Issue #323](https://github.com/MPags02/sunday-personnel/issues/323) · [NFL team passing totals](https://www.nfl.com/stats/team-stats/offense/passing/2024/reg/all)

The opening depth charts provide the age and attributes of starting quarterbacks, offensive linemen and front-seven defenders. The exposure-weighted totals use each week's changes in the team boxes. A passer's denominator is attempts plus sacks taken. A blocker's is charted offensive-line pass snaps, and a rusher's is charted rush opportunities. The rusher count measures assignments represented in the play chart. The report also tracks opening starters' exposure share, each club's most-used player's share and the number of players recorded in each role. Players signed during a week can use their ratings from the end-of-week roster. Exposure without an observed rating remains in the snap totals and is excluded from the weighted attributes.

The GM stays passive during the season, and the annual rollover lets the CPU handle every club's retention, six spring rounds, draft and camp. Each career retains the same observed GM club across years. This setup measures roster and rating changes under normal club management. Same-seed season deltas describe the drift, while a change in one measured role can coincide with play-calling, opponent and roster changes.

The raw season records also include fixture identities and opening starters. The archived home and away passing counts are reconciled to each club's box score. They provide the pass attempts faced by each defense, the sacks it made, and each team's points. The #326 full-season comparison uses these fields to check the schedules and compare sacks on the same attempts-plus-sacks denominator on both sides of the ball.

The observer smoke run used public `c0100fe0` with seed `32301`. It reconciled 544 games and matched offensive sacks taken to defensive sack credits in both seasons. The rate went from 1,027 sacks on 18,640 attempts plus sacks (5.51%) to 945 on 18,916 (5.00%). All charted exposures in the three roles had observed ratings. This is one calendar and checks the observer across an offseason.

## Earlier public-engine baseline

Six four-season careers on `c0100fe0` reconciled 6,528 regular-season games and 768 club-seasons. Defensive sack credits matched sacks taken in every cohort, and every measured exposure had a known rating. The first seed's first two seasons and the aggregate results reproduced byte for byte. [Earlier public-engine results](before-b119-results.json)

| Career season | Pass attempts | Sacks taken | Sack rate | Mean change from the same career's first season |
| --- | ---: | ---: | ---: | ---: |
| 1 | 109,980 | 7,208 | 6.15% | 0.00 percentage points |
| 2 | 110,938 | 6,211 | 5.30% | −0.84 percentage points |
| 3 | 111,360 | 5,769 | 4.93% | −1.22 percentage points |
| 4 | 111,038 | 6,006 | 5.13% | −1.01 percentage points |

Every seed took sacks less often in year four than in its opener. Weighted quarterback technique increased from 79.50 to 87.00 from year one to four. Blocker technique increased from 75.09 to 82.05, and rusher technique from 72.15 to 78.08. The most-used rusher took 18.4% of the club's charted rush opportunities in year one and 18.8% in year four, averaged across clubs. The earlier engine therefore reproduces the rate decline alongside a larger technique increase for quarterbacks and blockers, with little change in top-rusher usage. The b119 comparison will measure these same rates and ratings before selecting a personnel or play-level control.

## Opening-roster rating replay

The replay uses each calendar's 272 opening-season fixtures and the same game seeds across five arms. The teams keep their opening rosters, depth order and staff plans throughout the replay. The observer applies the measured year-one to year-four changes in power, speed, technique and awareness to quarterbacks, offensive linemen, or front-seven defenders separately. A fifth arm applies all three shifts together. Ratings stay within the engine's range. Game outcomes and calls can respond to those shifts.

The replay reconciles pass attempts and sacks against each final box. It counts pressure on attempts, sacks and scrambles with pass evidence, sacks among those marked pressures, and average release time on charted throws excluding spikes. Clock-stopping spikes still count as official attempts. This setup tests which group can drive a comparable change under the opening rosters. The actual year-four schedules, injuries and roster changes are part of the longitudinal result.

On public engine `c0100fe0`, the six calendars completed 8,160 games across the five arms. Repeating the first calendar reproduced all five arms byte for byte. The opening-roster control took a sack on 6.61% of attempts plus sacks. Charted pressure occurred on 23.20% of dropbacks and resulted in a sack 27.75% of the time. [Opening-roster replay results](opening-roster-ratings-results.json)

| Observed rating changes applied to | Pooled sack rate | Mean paired sack-rate change | Mean paired pressure-rate change | Mean paired sack conversion on pressure change |
| --- | ---: | ---: | ---: | ---: |
| Opening control | 6.61% | — | — | — |
| Quarterbacks | 5.67% | −0.94 pp | −0.90 pp | −3.00 pp |
| Offensive linemen | 6.23% | −0.38 pp | −1.57 pp | +0.32 pp |
| Front-seven defenders | 7.29% | +0.69 pp | +1.58 pp | +0.89 pp |
| All three groups | 5.84% | −0.77 pp | −0.81 pp | −2.37 pp |

The quarterback changes lowered sack rates in all six calendars and had the largest effect in both seed groups, with declines of 0.99 and 0.90 percentage points. Better blocking mainly reduced the frequency of pressure. Better rushers increased sack rates in every calendar. The combined changes lowered the rate in every calendar. Their effect on a fixed opening roster supports rechecking quarterback improvement and the conversion of pressure into sacks after b119 lands. The fixed-roster opening control runs separate game replays and has a different sack rate from the full first-season career simulation.

```sh
study=$PWD/Tools/Experiments/SacksAcrossSeasons
swiftc -parse-as-library -O -I "$bin/Modules" "$study/rating-replay.swift" \
    "$bin"/PersonnelCore.build/*.swift.o -o "$scratch/sack-rating-replay"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/sack-rating-replay" "$study/before-b119-results.json" \
    32301 32302 32303 32311 32312 32313 > "$scratch/ratings.jsonl"
python3 "$study/summarize_replay.py" "$(git -C "$engine" rev-parse HEAD)" "$scratch/ratings.jsonl" replay-results.json
```

## Reproduce

Use the landed b119 tree and the same seeds for the comparison with the earlier engine. Build a testing-enabled core in a separate absolute scratch directory.

```sh
study=$PWD/Tools/Experiments/SacksAcrossSeasons
engine=/absolute/path/to/engine-checkout
scratch=/absolute/path/to/study-build
swift build --package-path "$engine" -c release --target PersonnelCore \
    --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build --package-path "$engine" -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$bin/Modules" "$study/main.swift" "$bin"/PersonnelCore.build/*.swift.o \
    -o "$scratch/sacks-across-seasons"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/sacks-across-seasons" 4 32301 32302 32303 32311 32312 32313 \
    > "$scratch/seasons.jsonl"
python3 "$study/summarize.py" "$(git -C "$engine" rev-parse HEAD)" "$scratch/seasons.jsonl" results.json
```
