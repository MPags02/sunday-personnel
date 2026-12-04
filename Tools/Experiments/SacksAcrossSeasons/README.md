# League sack rates across career seasons

The observer follows every regular-season game in each career. It reports sacks taken per pass attempt plus sack, and reconciles the totals against the 272 archived game totals. Defensive sack credits are counted separately so changes in how defenders share credit can be distinguished from changes in how often the offense takes a sack. [Issue #323](https://github.com/MPags02/sunday-personnel/issues/323)

The opening depth charts provide the age and attributes of starting quarterbacks, offensive linemen and front-seven defenders. The exposure-weighted totals use each week's changes in the team boxes. A passer's denominator is attempts plus sacks taken. A blocker's is charted offensive-line pass snaps, and a rusher's is charted rush opportunities. The rusher count measures assignments represented in the play chart. The report also tracks opening starters' exposure share, each club's most-used player's share and the number of players recorded in each role. Players signed during a week can use their ratings from the end-of-week roster. Exposure without an observed rating remains in the snap totals and is excluded from the weighted attributes.

The GM stays passive during the season, and the annual rollover lets the CPU handle every club's retention, six spring rounds, draft and camp. Each career retains the same observed GM club across years. This setup measures roster and rating changes under normal club management. Same-seed season deltas describe the drift, while a change in one measured role can coincide with play-calling, opponent and roster changes.

The observer smoke run used public `c0100fe0` with seed `32301`. It reconciled 544 games and matched offensive sacks taken to defensive sack credits in both seasons. The rate went from 1,027 sacks on 18,640 attempts plus sacks (5.51%) to 945 on 18,916 (5.00%). All charted exposures in the three roles had observed ratings. This is one calendar and checks the observer across an offseason.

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
