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

## Short-ball reach trial

The first trial (`3e1f547a`) made the assigned defender see the flight and reach an inaccurate non-screen throw before the receiver. It used the existing directional scatter for a missed ball and the normal grip check. The three paired development calendars reconciled all 855 interceptions in the trial. The baseline had 1,312. Total points fell from 32,290 to 31,680 in 816 games in each arm.

| Air yards | Baseline INT rate | Trial INT rate | Trial INT and targets |
| --- | ---: | ---: | ---: |
| Behind line | 1.39% | 0.79% | 53 / 6,722 |
| 0–9 | 2.09% | 0.61% | 173 / 28,591 |
| 10–19 | 3.23% | 3.30% | 334 / 10,133 |
| 20+ | 6.03% | 6.00% | 295 / 4,917 |

The 0–9-yard rate fell below the comparison target. Closed windows at that depth fell from 344 interceptions in 5,772 throws to 93 in 5,722. The trial treated every throw that fell outside the actual window as a placement miss. Tight coverage can also spoil a well-placed throw. The next arm uses the unguarded completion window to distinguish those cases and lets the marker play the resulting location. The first trial stays out of the release queue. [Development results and window splits](short-miss-development.json)

### Closed window and placement

The second trial (`4dfae16c`) treated throws inside the unguarded window as reachable by the receiver, even if coverage spoiled the throw. It let a defender who saw the flight play that catchable ball from his charted position. On the same 816 games it recorded 907 interceptions, including 217 at 0–9 yards (0.76%). At that depth it recorded 138 closed-window picks and 79 open-window picks, compared with 93 and 80 in the first trial. The behind-line and 20+ rates were 0.85% and 6.05%. Total points were 31,724. The short rate still fell below the NFL comparison. The marker model estimated flight from downfield yards, even for throws that traveled across the formation to an outside target. The next arm measures his movement for the throw's actual flight. [Development results and window splits](short-placement-development.json)

### Actual flight time

The third trial (`d0ce2d95`) measured the marker's movement using the throw's actual flight. In 816 games, 207 of 28,574 targets at 0–9 yards were intercepted (0.72%). Behind the line the rate was 0.80%, and at 20+ it was 5.97%. There were 887 interceptions and 31,711 total points. Flight time alone did little to restore the missing short opportunities. [Development results and window splits](short-flight-development.json)

The #309 review also found that 47.5% of its short interceptions went to assigned markers who had never seen the throw. The earlier resolver can award a pick when the marker has no charted arrival. The new comparison keeps the vision check and tests whether free underneath zone defenders can reach the same ball from their existing release landmarks. [#309 finding on #306](https://github.com/MPags02/sunday-personnel/issues/306)

### Free underneath coverage

On the fourth trial (`66c0ff29`), 35 free underneath defenders attempted interceptions of 0–9-yard throws, and 22 caught the ball. The 0–9-yard rate was 0.82% across 28,553 targets. The rate behind the line was 0.80%. There were 915 interceptions and 31,737 total points in 816 games. Reaching a modeled spot from an underneath zone explains some picks, but the combined reach model still removes substantially more picks than the comparison supports. A separate arm on the original resolver isolates whether a marker saw the throw on its uncharted short fallback path, the specific assignment error measured by #309. [Development results and defender counts](short-zone-development.json)
