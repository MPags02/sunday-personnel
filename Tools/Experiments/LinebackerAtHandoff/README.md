# Inside linebacker run fits

Across three complete 272-game regular-season schedules on `8c7fd27`, linebackers made 131 of 2,720 named primary stops on runs that lost yards. On ordinary RB handoffs, linebackers made 22 of 1,917 named stops for loss. The original gamebooks already include the ball carrier, play call, first contact and final stopping spot.

| Ordinary RB handoff | Runs | Losses | Named primary stop on a loss | LB primary stops on losses |
| --- | ---: | ---: | ---: | ---: |
| Early penetration | 7,252 | 2,226 | 1,894 | 0 |
| Block developing | 11,700 | 26 | 23 | 22 |
| Open crease | 11,569 | 0 | 0 | 0 |

The early front models a playside interior lineman and an edge rusher against actual blockers. The regular fit can give a linebacker contact behind the line. In 1,919 ordinary carries it did. How the runner travels after an early wrap is a separate question from whether a linebacker can read and enter an open gap.

## The path before first contact

In the NFL's 2022 Weeks 1–9 tracking, 55 losing RB handoffs had a named inside linebacker as the nearest defender within 1.5 yards at the first-contact frame, with recorded tackle or assist credit. Six started within two yards of the line. Twenty-five started at least four yards deep. The other 24 started between two and four yards deep. Among 375 gains of three or more with the same contact criteria, the medians showed a different approach. [NFL competition data and definitions](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data)

| Final outcome | Named LB contacts | Snap depth | Handoff depth | Downhill movement by handoff | Speed at handoff | First-contact depth |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Loss | 55 | 3.76 yd | 1.87 yd | 2.03 yd | 4.51 yd/s | −2.57 yd |
| Gain of 0–2 | 182 | 4.11 yd | 2.50 yd | 1.44 yd | 3.50 yd/s | −0.60 yd |
| Gain of 3+ | 375 | 4.27 yd | 3.25 yd | 0.92 yd | 2.73 yd/s | 1.99 yd |

Myles Jack started 4.09 yards deep and had moved 2.31 yards downhill when Joe Mixon took the handoff. First contact occurred 2.94 yards behind the line on the recorded three-yard loss. Baron Browning started 0.34 yards deep on Phillip Lindsay's two-yard loss. On a six-yard gain by Alvin Kamara, Rashaan Evans started nearly five yards deep and had moved only 0.64 yards downhill at the exchange. The observer also reports the closest offensive lineman, tight end or fullback at the handoff. Proximity alone cannot establish a blocking assignment or who beat it.

## What happens after an early hit

These are running back handoffs with more than two yards to go. Each sample requires a named first-contact linebacker who was credited on the completed tackle. The tracking sample uses the nearest defender within 1.5 yards with NFL tackle or assist credit and an ILB/MLB designation. The simulation uses its recorded first contact and primary/assist IDs and a listed LB. The table uses whole-yard first-contact depth for both samples. Roster positions, final ball spots and the precision of the two contact records differ.

| Contact depth | Simulated plays ending in a loss | NFL plays ending in a loss |
| --- | ---: | ---: |
| −3 yd | 11 / 67 | 22 / 24 |
| −2 yd | 11 / 382 | 16 / 39 |
| −1 yd | 9 / 1,150 | 3 / 71 |

In the current game a glancing wrap can move the reported first contact backward while adding a similar distance to the runner's subsequent gain. These data call for testing the defender's actual arrival and the direction of both players at contact. The samples cannot tell which defender to credit on an anonymous play.

## Replay

With Python and DuckDB installed, point the observer at the NFL competition CSVs or equivalent Parquets. The checked output records the sample counts and all three named play IDs. The raw-CSV and Parquet readers reproduced the same 107 linebacker observations in the three witness games. [NFL data](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data) · [tracking results](nfl-tracking-results.json)

```sh
python tracking.py /path/to/nfl-big-data-bowl-2024
```

Compile `main.swift` against the release PersonnelCore module from `8c7fd27`. Each seed uses its real 18-week schedule and both opponents' normal weekly plans. Each game starts with the opening roster snapshot. The sample describes 816 completed games across three leagues. An independent GM replay of one club's consecutive 2026–28 seasons is linked from the original report. [Calendar results](gamebooks.json) · [Three-year GM replay](https://github.com/MPags02/sunday-personnel/tree/3b867cfad90cd517b2c9c71989df42c424d76bb8/Tools/Experiments/TacklesForLoss) · [Issue 155](https://github.com/MPags02/sunday-personnel/issues/155)

```sh
swift build --package-path ../../.. -c release
PRODUCTS=$(swift build --package-path ../../.. -c release --show-bin-path)
swiftc -O -I "$PRODUCTS/Modules" main.swift "$PRODUCTS"/PersonnelCore.build/*.o -o linebacker-study
./linebacker-study 28501 71318 843917
```
