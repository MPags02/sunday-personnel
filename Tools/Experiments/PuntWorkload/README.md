# Full-season punt workload

The issue names a 124-punt 2028 season by Julian Burns. The issue gives the quarterback's attempts, completions and sacks but no career seed, source revision or save. The separate Mill Creek gamebooks provide a reproducible historical comparison while the current-career observer checks which offenses punt often and how those punts are credited.

## Historical gamebooks

The two 2027 Mill Creek seasons were played through the weekly career calendar on the same historical source. The two arms kept the same quarterback and kicking positions. Points include all team scoring. The existing gamebook analysis counts possessions with a scrimmage snap. [Rebuilding offense evidence](https://github.com/MPags02/sunday-personnel/tree/8ea62ed171be3a6738c73b3032c4595f432f5b48/Tools/Experiments/RebuildingOffense)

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

## League and NFL reference

The historical public game averaged 4.81 punts and 2.33 sacks taken per team-game across 24 leagues. The 2024 NFL averaged 3.74 punts and 2.42 sacks taken. The game's punt excess appeared alongside a similar league-wide sack rate. In the 408 featured historical games, 1,247 of 2,245 drives starting at the own 20 or deeper ended in punts (55.5%). Drives beginning farther upfield ended in punts 2,963 times in 7,187 possessions (41.2%). This comparison measures field-position association across the featured games. The two league-wide rates use every team-game in their respective samples. [Archived scoring and possession results](https://github.com/MPags02/sunday-personnel/blob/1f1ecf094123a18c7fb7fbb79f640d9753bc79cd/Tools/Experiments/ScoringAcrossTheLeague/league-and-drive-results.json)

Thomas Morstead led with 99 punts in 2023. Corey Bojorquez led with 89 in 2024 and 93 in 2025. The 124 punts reported for Burns exceeded the highest of those three seasons by 25. [NFL 2023 punting leaders](https://www.nfl.com/stats/player-stats/category/punts/2023/reg/all/puntingpunts/desc) · [NFL 2024 punting leaders](https://www.nfl.com/stats/player-stats/category/punts/2024/reg/all/puntingpunts/desc) · [NFL 2025 punting leaders](https://www.nfl.com/stats/player-stats/category/punts/2025/reg/all/puntingpunts/desc)

## Reproduce the current-career observation

Run from a clean worktree. Choose a new scratch directory. The build attaches an observer to the game-record callback in that scratch source copy while the league follows the same regular season, playoffs, retention, free agency, draft and camp as a CPU career. The callback reads game data. The rules and seeded random streams follow their ordinary paths.

```sh
study=Tools/Experiments/PuntWorkload
scratch=/absolute/path/to/empty/punt-workload-scratch
sh "$study/build.sh" "$scratch"
for seed in 96317 61017; do
    SWIFT_DETERMINISTIC_HASHING=1 "$scratch/punt-workload" "$seed" 2 > "$scratch/$seed.jsonl"
done
python3 "$study/summarize.py" "$scratch/96317.jsonl" "$scratch/61017.jsonl"
```

Each league season has 272 regular-season games and 17 games per club. The analysis compares the bottom and top eight scoring clubs in each season. Offensive possessions split at kickoffs, possession changes, turnovers, kicks and period boundaries that end a half. A kickoff return touchdown does not add a scrimmage possession. The opening field position comes from the first offensive event, including a penalty before the first snap. Third- and fourth-down conversion rates use scrimmage plays. Accepted penalties appear separately.

The observer matches punt plays to the credited punter in each game, sums those totals to the end-of-season lines and checks the archived career total against all observed seasons. The comparison can report a player named Julian Burns if one appears. Reproducing the original 2028 case still requires its original career data.
