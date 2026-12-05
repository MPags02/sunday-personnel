# League sack rates across career seasons

The observer follows every regular-season game in each career. It reports sacks taken per pass attempt plus sack, and reconciles the totals against the 272 archived game totals. Defensive sack credits are counted separately so changes in how defenders share credit can be distinguished from changes in how often the offense takes a sack. The 2024 NFL benchmark on the same denominator is 6.87%, from 1,314 sacks and 17,811 pass attempts. [Issue #323](https://github.com/MPags02/sunday-personnel/issues/323) · [NFL team passing totals](https://www.nfl.com/stats/team-stats/offense/passing/2024/reg/all)

The opening depth charts provide the age and attributes of starting quarterbacks, offensive linemen and front-seven defenders. The exposure-weighted totals use each week's changes in the team boxes. A passer's denominator is attempts plus sacks taken. A blocker's is charted offensive-line pass snaps, and a rusher's is charted rush opportunities. The rusher count measures assignments represented in the play chart. The report also tracks opening starters' exposure share, each club's most-used player's share and the number of players recorded in each role. Players signed during a week can use their ratings from the end-of-week roster. Exposure without an observed rating remains in the snap totals and is excluded from the weighted attributes.

The GM stays passive during the season, and the annual rollover lets the CPU handle every club's retention, six spring rounds, draft and camp. Each career retains the same observed GM club across years. This setup measures roster and rating changes under normal club management. Same-seed season deltas describe the drift, while a change in one measured role can coincide with play-calling, opponent and roster changes.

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

## Current quarterback-record follow-up

The [older age study](https://github.com/MPags02/sunday-personnel/actions/runs/47515156175) and [current quarterback-review study](https://github.com/MPags02/sunday-personnel/actions/runs/47521024895) supply six matched nine-season careers per revision. These rates use all recorded quarterback attempts and sacks, including backups. The exposure denominator is pass attempts plus sacks. The gamebook-reconciled observer above also records blocker and rusher exposure. This reused data measures the quarterback-record rate and the same-quarterback subset.

| Source | Year 1 | Year 2 | Year 3 | Year 4 | Year 9 | Year 4 less Year 1 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Current public main | 6.23% | 5.08% | 4.59% | 4.24% | 4.01% | -1.99 pp |
| Current plus #356 | 6.24% | 5.16% | 4.58% | 4.25% | 4.09% | -1.98 pp |
| Earlier public base | 6.20% | 5.24% | 4.62% | 4.44% | 4.36% | -1.76 pp |
| Earlier base plus #251 | 6.56% | 5.91% | 5.62% | 5.22% | 5.20% | -1.34 pp |
| Earlier base plus #251 and #331 | 6.53% | 6.04% | 5.51% | 5.25% | 5.14% | -1.27 pp |

On public `0204941e`, the year-four decline was 1.99 points, with a career-resampled interval of −2.21 to −1.71 points. Among the 136 passers with at least 100 attempts-plus-sacks in both years, the exposure-weighted rate fell from 5.61% to 3.92%. Both seasons use the same player's harmonic-mean opportunity weight. The decline persists within that retained group.

The #251 preview reduced the earlier base's year-four decline from 1.76 to 1.34 points. The later rate remained around 5.2%. Claude's #356 quarterback review left the current long-run pattern close to the released engine. The next matched exposure replay follows the current engine and its #251 projection with gamebook reconciliation, weekly blocker and rusher ratings, and starter shares.
