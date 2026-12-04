# Full-season punt workload

The issue reports 124 punts by Julian Burns in 2028. The original save and the matching seed and engine revision are unavailable, so the reported total remains unverified. The documented Mill Creek gamebooks provide a historical comparison. The current-career observer checks which offenses punt often and how those punts are credited.

## Historical gamebooks

The two 2027 Mill Creek seasons were played through the weekly career calendar on historical engine `d520db86` with seed `96317`. Both arms kept quarterback Damon Logan. Gideon Banks was credited with all 138 punts in the first arm. The alternate arm recorded 133 team punts. Points include all team scoring. The existing gamebook analysis counts possessions with a scrimmage snap. [Rebuilding offense evidence](https://github.com/MPags02/sunday-personnel/tree/8ea62ed171be3a6738c73b3032c4595f432f5b48/Tools/Experiments/RebuildingOffense) · [Archived Banks totals](https://github.com/MPags02/sunday-personnel/issues/25#issuecomment-7297844710)

| Mill Creek regular season | Acquired tackle | Drafted tackle |
| --- | ---: | ---: |
| Points | 55 | 73 |
| Punts | 138 | 133 |
| Possessions with a scrimmage snap | 199 | 194 |
| Punts per such possession | 69.3% | 68.6% |
| Average starting spot, yards from own goal | 25.14 | 25.91 |
| Third-down conversions | 61/247 | 63/240 |
| Average third-down distance | 8.33 | 8.10 |
| Yards per first- or second-down snap | 3.02 | 3.26 |
| Possessions with a scrimmage snap inside the opposing 20 | 10 | 17 |

The team that scored 55 points averaged 4.66 scrimmage snaps per possession. Slightly better early-down gains in the other arm coincided with shorter third downs and more scoring opportunities, but both teams punted on more than two thirds of their possessions. The examples measure an offense with multiple weak units. They cannot isolate the effect of one player or one play-call rule.

To reconcile the same case from saved files, set `PYTHONPATH` to the `Tools` directory of the historical source revision and pass each arm's `opening-day.career` and `season-end.career` to `historical.py`. The engine takes its usual weekly actions in a separate copy of the opening save. The observer checks both final scores against the archived schedule, each weekly punt count against the box score, and each punter's club count against his season archive.

```sh
PYTHONPATH="$historical_repo/Tools" python3 Tools/Experiments/PuntWorkload/historical.py \
  "$historical_engine" "$arm/opening-day.career" "$arm/season-end.career" "$replay_folder" > "$report"
```

## Recovering a comparable high-punt season on Mac

The historical Windows engine source in `8ea62ed1` also ran on Mac with a single-process file lease adapter, using seed `96317` and deterministic hashing. That replay produced different draft and game results. It independently confirmed two punters above 124 punts. In both arms all 17 sets of game scores matched their saved schedules, and every credited punt matched the box score and the season archive.

| Mill Creek regular season | Acquired tackle | Drafted tackle |
| --- | ---: | ---: |
| Featured punter | Diego Taylor | Gideon Banks |
| Punts in 2027 | 130 | 129 |
| Career punts through 2027 | 244 | 137 |
| Team points | 114 | 141 |
| Possessions with a scrimmage snap | 209 | 196 |
| Average starting spot, yards from own goal | 26.74 | 26.38 |
| Third-down conversions | 56/240 | 58/234 |
| Sacks taken | 50 | 62 |
| Accepted offensive penalties | 46 | 51 |
| Fourth-down conversions | 8/26 | 11/21 |

Both offenses converted fewer than one fourth of their third downs. Starting field position was within half a yard across the two arms. The tackle acquisition arm punted once more despite taking 12 fewer sacks. The weekly punt counts and both archived career totals are in the [acquired tackle replay](historical-trade.json) and [drafted tackle replay](historical-keep.json).

## League and NFL reference

The historical public game averaged 4.81 punts and 2.33 sacks taken per team-game across 24 leagues. The 2024 NFL averaged 3.74 punts and 2.42 sacks taken. The game's punt excess appeared alongside a similar league-wide sack rate. In the 408 featured historical games, 1,247 of 2,245 drives starting at the own 20 or deeper ended in punts (55.5%). Drives beginning farther upfield ended in punts 2,963 times in 7,187 possessions (41.2%). This comparison measures field-position association across the featured games. The two league-wide rates use every team-game in their respective samples. [Archived scoring and possession results](https://github.com/MPags02/sunday-personnel/blob/1f1ecf094123a18c7fb7fbb79f640d9753bc79cd/Tools/Experiments/ScoringAcrossTheLeague/league-and-drive-results.json)

Thomas Morstead led with 99 punts in 2023. Corey Bojorquez led with 89 in 2024 and 93 in 2025. The 124 punts reported for Burns exceeded the highest of those three seasons by 25. [NFL 2023 punting leaders](https://www.nfl.com/stats/player-stats/category/punts/2023/reg/all/puntingpunts/desc) · [NFL 2024 punting leaders](https://www.nfl.com/stats/player-stats/category/punts/2024/reg/all/puntingpunts/desc) · [NFL 2025 punting leaders](https://www.nfl.com/stats/player-stats/category/punts/2025/reg/all/puntingpunts/desc)

## Full-calendar observation

The observer completed 1,088 regular-season games across four league seasons on `824a44b2`, using seeds `96317` and `61017`. The table compares the bottom and top eight offenses per season by touchdowns per possession, for 32 team-seasons in each group. Repeating the comparison by team points produced 5.12 and 3.45 punts per game. [Counts, alternate ranking, and weekly punter totals](results.json)

| Per club or drive | Weaker offenses | Stronger offenses |
| --- | ---: | ---: |
| Punts per game | 5.10 | 3.36 |
| Possessions ending in a punt | 46.6% | 32.4% |
| Mean starting yard line from own goal | 29.79 | 30.28 |
| Mean third-down yards to go | 7.66 | 6.93 |
| Third-down conversion rate | 33.5% | 46.2% |
| Sacks taken per game | 2.82 | 1.93 |
| Accepted offensive penalties per game | 2.31 | 2.41 |
| Fourth-down scrimmage attempts per game | 1.17 | 0.80 |
| Fourth-down conversion rate | 49.8% | 64.5% |
| Mean yards to go when punting | 8.86 | 8.51 |

The offensive groups started within half a yard of each other on average. The group with more punts faced longer third downs, converted less often, and took about one additional sack per game. Its fourth-down attempts were more frequent and less successful. These differences are associations across the observed schedules.

Fernando Brown led the sample with 103 punts over 17 Cascade Ridge games in 2026. His game high was nine. In 2027 he added ten punts in three games with Bayou Port, bringing his reconciled career total to 113. Another check separated Edwin Cortez's 68 punts from Blue Ridge's 82 team punts in 2027.

## Reproduce the current-career observation

Run from a clean worktree. Choose a new scratch directory. The build attaches an observer to the game-record callback in that scratch source copy while the league follows the same regular season, playoffs, retention, free agency, draft and camp as a CPU career. The callback reads game data. The rules and seeded random streams follow their ordinary paths.

```sh
study=Tools/Experiments/PuntWorkload
scratch=/absolute/path/to/empty/punt-workload-scratch
sh "$study/build.sh" "$scratch" 824a44b2
for seed in 96317 61017; do
    SWIFT_DETERMINISTIC_HASHING=1 "$scratch/punt-workload" "$seed" 2 > "$scratch/$seed.jsonl"
done
python3 "$study/summarize.py" "$scratch/96317.jsonl" "$scratch/61017.jsonl"
```

Each league season has 272 regular-season games and 17 games per club. The analysis compares the bottom and top eight clubs by team points, then repeats the comparison using offensive touchdowns per possession to isolate the offense. Offensive possessions split at kickoffs, possession changes, turnovers, kicks and period boundaries that end a half. A kickoff return touchdown does not add a scrimmage possession. The opening field position comes from the first offensive event, including a penalty before the first snap. Third- and fourth-down conversion rates use scrimmage plays. Accepted penalties appear separately.

The observer matches punt plays to the credited punter in each game, sums those totals to the end-of-season lines and checks the archived career total against all observed seasons.
