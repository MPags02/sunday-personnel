# Interceptions by target depth

[#306](https://github.com/MPags02/sunday-personnel/issues/306) describes an excess of short interceptions among returned picks. The chart below covers all named, depth-charted targets and interceptions, including touchbacks. The share of picks at a particular depth depends on how many throws are made there and how often each throw is intercepted.

## Archived comparison

The counts come from the checked-in [SecondaryBallSkills matched calendars](../SecondaryBallSkills/matched-calendars.json). The comparison covers all its regular-season named targets. The release arm predates this issue. The NFL arm uses 2021–25 nflverse play-by-play. Its [extraction script](../SecondaryBallSkills/nfl.py) excludes no-plays, conversions and targets without a named receiver or recorded air yards. [nflverse play-by-play documentation](https://nflreadr.nflverse.com/reference/load_pbp.html)

| Air yards | Engine targets | Engine INT | NFL targets | NFL INT | Engine INT rate | NFL INT rate |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Behind line | 22,687 | 331 | 15,071 | 117 | 1.46% | 0.78% |
| 0–5 | 52,773 | 1,064 | 30,195 | 344 | 2.02% | 1.14% |
| 6–12 | 50,010 | 1,207 | 19,893 | 488 | 2.41% | 2.45% |
| 13–19 | 6,039 | 281 | 11,255 | 449 | 4.65% | 3.99% |
| 20+ | 11,009 | 665 | 10,054 | 616 | 6.04% | 6.13% |

Only 12.0% of engine targets were 13 or more yards downfield, versus 24.6% in the NFL sample. The engine intercepted behind-the-line and 0–5-yard targets more often. Per-target interception rates at 20 or more yards were within a tenth of a percentage point. Increasing the deep interception chance alone would leave the short-throw excess and the different mix of targets in place.

Across the archived named targets, the engine interception rate was 2.49% and the NFL rate was 2.33%. Applying the NFL's per-depth rates to the engine's target mix gives 2.05%. Applying the engine's rates to the NFL's target mix gives 2.82%. These weighted comparisons show how the mix of targets can mask the excess turnover risk on short throws.

The resolver gives an inaccurate pass an interception chance even when no defender was charted at the catch point. Its chance also includes pressure, the read window and quarterback risk. The catch-point arrival check runs on non-screen first and second reads and on bracketed outlets. Count both the windows and actual arrivals before changing either mechanism.

## Reproduce the current-engine observer

The observer runs the complete 272-game regular-season schedule for each generated league. It reconciles each game's interception events with its quarterback lines. Keep the named-target denominator separate from official attempts. The total counts include all spots. The field-only split excludes targets at or across the goal line. An interception with a charted catch-point defender can still use the generic interception chance, so the charted-arrival fields report evidence at the catch, rather than infer the exact resolver branch.

```sh
study=Tools/Experiments/InterceptionsByDepth
scratch=/absolute/path/to/interceptions-study-scratch
swift build -c release --target PersonnelCore --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
build=$(swift build -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$build/Modules" "$study/main.swift" \
    "$build"/PersonnelCore.build/*.swift.o -o "$scratch/interceptions-by-depth"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/interceptions-by-depth" 30601 30602 30603 > "$scratch/baseline.json"
python3 "$study/compare.py" "$scratch/baseline.json"
```

Development calendars use seeds 30601 through 30603. Seeds 30611 through 30613 are reserved for an independent test of a candidate. Pass a candidate JSON file as the optional second input to compare the same seeds and recompute the weighted interception rates. The summary uses the four depth bands from #306.

## Current engine development baseline

The observer reconciled all 1,312 interceptions in 816 games with the quarterback lines. The 52,153 official attempts included 50,350 named targets with air yards.

| Air yards | Targets | Interceptions | Rate per target | Interceptions without a charted arrival |
| --- | ---: | ---: | ---: | ---: |
| Behind line | 6,743 | 94 | 1.39% | 91 |
| 0–9 | 28,614 | 597 | 2.09% | 550 |
| 10–19 | 10,097 | 326 | 3.23% | 157 |
| 20+ | 4,896 | 295 | 6.03% | 134 |

Below 10 air yards, 641 of 691 interceptions had no charted arrival. At 0–9 yards, closed windows accounted for 344 interceptions on 5,772 targets and open windows for 253 on 22,842. The current catch-point model normally starts tracking the receiver's own marker at 10 air yards. That makes the next comparison a test of whether a defender could reach the actual miss on shorter throws. [Current baseline and read splits](current-development-baseline.json)

## Vision check on uncharted short throws

The reported #309 defect has a direct control on this branch. When the short fallback would award a misplaced non-screen throw to its uncharted marker, it checks the vision already recorded for that marker. The existing circumstances for a charted contest and longer throws still determine those plays. [#309 finding on #306](https://github.com/MPags02/sunday-personnel/issues/306)

| Air yards | Development targets, control / candidate | Development INT rate, control / candidate | Held-out targets, control / candidate | Held-out INT rate, control / candidate |
| --- | ---: | ---: | ---: | ---: |
| Behind line | 6,743 / 6,716 | 1.39% / 0.88% | 7,375 / 7,317 | 1.37% / 0.94% |
| 0–9 | 28,614 / 28,587 | 2.09% / 1.12% | 29,029 / 29,078 | 2.03% / 1.12% |
| 10–19 | 10,097 / 10,283 | 3.23% / 3.09% | 10,339 / 10,348 | 2.81% / 2.93% |
| 20+ | 4,896 / 4,944 | 6.03% / 6.17% | 5,038 / 5,030 | 5.60% / 5.88% |

Each arm reconciled 816 games in each cohort. On throws under 10 air yards, picks assigned to unseen, uncharted non-screen markers fell from 314 to zero in development and 291 to zero held out. Across both cohorts the share of picks on throws under ten air yards fell from 53.6% to 38.8%. The control compiled from public `adff67d0` exactly reproduced the archived `1e8ec444` development scoreboard, official attempts and interceptions by seed. [Paired results and visibility counts](vision-gate-results.json)

The 2022–25 NFL play-by-play reference covers 1,087 regular-season games. Its exact four-band interception rates were 0.76%, 1.43%, 3.65% and 6.03%. The 2024 extract matched the official 17,811 attempts and 387 interceptions, including 10 picks without a named target and depth. The per-depth denominators use named targets with recorded air yards. [Counts and file hashes](nfl-2022-25-depth.json) · [nflverse play-by-play](https://nflreadr.nflverse.com/reference/load_pbp.html) · [2024 NFL passing totals](https://www.nfl.com/stats/team-stats/offense/passing/2024/reg/all)

Reproduce the four-season NFL split with `python3 Tools/Experiments/InterceptionsByDepth/nfl.py OUTPUT.json --first-season 2022`. Use `--cache-directory` to reuse downloaded nflverse season files.

### Quarterback technique sensitivity

The development calendars replayed with each quarterback's technique moved by ten points in each direction. Other skills, opponent schedules and game seeds were held fixed. At −10 technique, the 0–9-yard interception rate went from 2.41% to 1.35%. At +10 it went from 1.84% to 1.05%. In both cases the trial removed every uncharted short interception assigned to a non-screen marker who had failed to see the throw. At 20 or more yards, the candidate rates were 6.38% and 6.15%. [Sensitivity results](vision-technique-sensitivity.json)

Run either sensitivity with `interceptions-by-depth --qb-technique-shift -10 30601 30602 30603` or `interceptions-by-depth --qb-technique-shift 10 30601 30602 30603` on each arm.
