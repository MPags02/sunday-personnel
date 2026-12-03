# Game clock replay

The 2022 and 2023 NFL regular-season data guided the timing changes. During an ordinary stretch, the mean was 39.29 seconds from one snap to the next when the next play used a huddle and 28.83 seconds when it used no huddle. Observed live play averaged 4.91 seconds across those intervals. The previous sim spent 6.5 seconds on a typical live play and 33.5 seconds waiting to snap again. The new clock varies live time by the play and the gain, lets the offense hurry as its scoring window closes, and measures late sideline stoppages at the whistle. Early sideline exits resume when the ball is ready for play. [NFL play-by-play data](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [NFL Rule 4, Section 3](https://media.nfl.com/content/dam/communications/Official%20Playing%20Rules/2025%20Official%20Playing%20Rules.pdf#page=18)

## Held-out result

The simulation replays 1,632 fixtures on each engine using the same rosters, matchups and starting seeds. The baseline is `7f38b721`. The independent NFL reference includes 544 regular-season games from 2024 and 2025.

| Situation | Prior game | Revised game | NFL reference |
| --- | ---: | ---: | ---: |
| Ordinary inbounds, seconds between snaps | 39.99 | 38.18 | 38.37 |
| Early sideline exit, seconds between snaps | 26.58 | 34.88 | 36.06 |
| Late sideline exit, seconds between snaps | 6.40 | 6.25 | 6.54 |
| Incompletion, seconds between snaps | 6.42 | 4.62 | 4.91 |
| Inbounds in the last two minutes before halftime | 30.25 | 24.05 | 26.38 |
| Inbounds while trailing in the last five minutes | 33.71 | 26.17 | 27.22 |
| Inbounds while leading in the last five minutes | 43.94 | 39.30 | 37.84 |
| Inbounds while tied in the last five minutes | 40.05 | 31.77 | 33.81 |
| Inbounds before a punt or field goal | 39.88 | 37.60 | 39.53 |
| Regulation possessions per team per game | 10.85 | 11.55 | 10.53 |
| Regulation scrimmage snaps per team per game | 60.65 | 64.66 | 60.44 |
| Points per team per game, including overtime | 21.14 | 22.24 | 22.96 |

The revised game averaged four more scrimmage snaps and 0.71 more possessions per team. Possessions and snaps already ran slightly high in this baseline and rose further. Use the conditional snap intervals to judge the clock change and the game totals to track its effect on scoring. The development replay used four other rosters and moved ordinary intervals from 39.98 to 38.17 seconds against 37.95 in its NFL reference.

The harness plays the full schedule with each league's opening depth charts and fresh game rosters for every fixture. The timing comparison uses adjacent snaps by the same offense in the same drive and quarter, with no intervening timeouts, warnings or penalties. Live NFL durations use valid snap and end-of-play timestamps. Game-clock seconds are rounded individually. NFL possessions use the feed's drive boundaries and simulation possessions use the game record.

## Reproduce

Run the same harness against the baseline and revised checkouts. Set `timing_study` to the absolute path of this directory in the revised checkout, then run from each revision with a separate output filename.

```sh
swift build -c release
timing_build=$(swift build -c release --show-bin-path)
swiftc -O -I "$timing_build/Modules" "$timing_study/main.swift" \
    "$timing_build"/PersonnelCore.build/*.swift.o -o /tmp/sunday-game-timing
/tmp/sunday-game-timing 61871 4 > development.jsonl
/tmp/sunday-game-timing 65357 6 > held-out.jsonl
python3 "$timing_study/compare.py" sim baseline-held-out.jsonl revised-held-out.jsonl
python3 "$timing_study/compare.py" nfl play_by_play_2024.csv.gz play_by_play_2025.csv.gz
```
