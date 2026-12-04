# Pass-rush sensitivity to the blocker and rusher ratings

This study isolates the duel in `Passing.resolve`. The quarterback, receivers, coverage and random draws are fixed within each attack. One set of matchups changes the protection score while holding rush at 70. The other changes rush while holding protection at 70. These are the effective matchup scores after the engine's positional weights. Changing the rusher can affect approach time as well as engagement time.

The study counts contact duration, time to threaten the pocket, threats by 2.5 seconds, pressures before the planned release, and sacks. Quick game and Spread vertical run the same draws independently. The single rusher has no blitz or protection help. The comparison holds the attack fixed and complements the separate #325 work on how coaches mix concepts in full games.

The game models movement to the quarterback after the blocker loses contact. ESPN's tracking-based pass block and pass rush win rates evaluate whether a block holds or is beaten within 2.5 seconds. The simulation's threat clock reports arrival at the pocket. An independent study of 153,138 NFL blocker–rusher interactions also accounts for double teams and matchup quality. These timing and denominator differences matter when using season win-rate ranges to evaluate the simulation. [ESPN Analytics season leaderboard](https://www.espn.com/nfl/story/_/id/46138675/2025-nfl-win-rates-top-teams-players-rankings-pass-run-block) · [Opponent-adjusted NFL study](https://wsb.wharton.upenn.edu/opponent-adjusted-evaluation-of-nfl-pass-blocking-and-pass-rushing-performance/) · [Issue #326](https://github.com/MPags02/sunday-personnel/issues/326)

For scale, ESPN reported a 2025 team pass rush win rate of 41.3% for fourth-ranked Pittsburgh and 29.1% for 30th-ranked Indianapolis, a difference of 12.2 percentage points. Its pass block win rates for Houston and the Chargers were 55.5% and 53.9%, ranked 30th and 32nd. These reference points describe a regular season with actual protection and rushing assignments. [ESPN's 2025 team figures published by ABC7](https://abc7ny.com/post/2026-nfl-season-ranking-best-worst-positional-groups/19712643/)

## Isolated baseline

Each of the 18 matchup and attack combinations on public engine `c0100fe0` used the same 16,384 seeds. All threat times matched the duel clock and a complete repeat reproduced the results byte for byte. [Timing and outcome counts](baseline-results.json)

| Protection | Rush | Mean contact time | Mean threat time | Threat by 2.5 s | Quick game pressure | Spread vertical pressure |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 60 | 70 | 1.54 s | 2.91 s | 36.96% | 14.98% | 28.06% |
| 70 | 70 | 1.76 s | 3.13 s | 32.34% | 13.26% | 24.78% |
| 80 | 70 | 2.00 s | 3.37 s | 28.43% | 11.85% | 21.83% |
| 70 | 60 | 2.00 s | 3.41 s | 27.39% | 11.05% | 20.94% |
| 70 | 80 | 1.54 s | 2.87 s | 38.27% | 15.94% | 29.24% |

Adding 10 protection points extended contact by 13.9% and the total time to threaten by 7.8%. At equal ratings, the two attacks differed by 11.52 percentage points of pressure despite sharing the same duel clock. Equal rating gaps achieved through the rusher also changed the trip to the pocket. The next comparison needs realistic score distributions and support assignments so a change in the isolated duel can be evaluated at team level.

## Opening-roster comparison

Each of six opening leagues pairs all 32 offenses with every other defense. Every pair gets the same 32 draws per attack, split across both tackles. The engine chooses the edge and inside matchups from the opening rosters. It also supplies the inside help recognition and contact timing. The quarterback, receivers, coverage, field position and personnel package are fixed, so the team spreads reflect the blockers, rushers and their support. The comparison uses the starting rosters throughout and records pressure and sacks per dropback.

The replay tests the existing engagement sensitivity and two trial multipliers, 1.5 and 2.0. It stretches the rating gap passed to the clock after the formation and support decisions are set. This adjusts the duration of contact while retaining approach time, equal-rating timing, formation and the help assignment decisions across trials. The trials test how much the pressure and sack spread responds across teams and how much league-wide rates move.

Team spread is the difference between the 90th- and 10th-percentile club rates within a league, calculated separately for offenses and defenses. The summary averages paired changes across the original and independent seed groups separately, and checks the offensive and defensive totals against each other.

The replay completed 1,142,784 dropbacks on public `c0100fe0`. An exact repeat matched byte for byte. Within the six leagues, the average standard deviation of the effective rating gap was 15.24 points at the edge and 13.52 inside. Each club contributed 992 dropbacks per attack and multiplier. [Roster replay summary](roster-summary.json)

| Independent seed group | Engagement sensitivity | Pressure rate | Sack rate | Spread in sacks allowed | Spread in sacks made |
| --- | ---: | ---: | ---: | ---: | ---: |
| Quick game | 1.0× | 11.56% | 2.51% | 0.59 pp | 2.65 pp |
| Quick game | 1.5× | 12.25% | 2.68% | 0.70 pp | 2.54 pp |
| Quick game | 2.0× | 13.01% | 2.84% | 0.96 pp | 2.93 pp |
| Spread vertical | 1.0× | 16.07% | 4.70% | 1.37 pp | 3.42 pp |
| Spread vertical | 1.5× | 17.54% | 5.11% | 1.99 pp | 3.80 pp |
| Spread vertical | 2.0× | 19.01% | 5.51% | 2.46 pp | 4.56 pp |

Both cohorts showed wider spreads in pressure allowed at both higher sensitivities. At 2.0×, Spread vertical's independent-cohort spread in sacks allowed widened by 1.09 percentage points, while average pressure rose by 2.94 points and average sacks by 0.81 points. Quick game's spread in sacks allowed grew by 0.37 points and its average pressure rose by 1.45 points. These changes vary by concept and carry a league-wide pressure cost under the old timing model.

The 2025 NFL team tables reconcile 17,439 attempts and 1,287 sacks on each side of the ball. Using sacks divided by attempts plus sacks, the 90th-to-10th-percentile team spread was 5.13 percentage points for sacks allowed and 4.77 for sacks made. Those rates cover every regular-season situation and exclude scrambles. The roster trial uses standardized dropbacks with fixed concepts, so a full-season test with the revised pressure calibration and the coach's actual calls is needed to select a multiplier. [NFL offense totals](https://www.nfl.com/stats/team-stats/offense/passing/2025/reg/all) · [NFL defense totals](https://www.nfl.com/stats/team-stats/defense/passing/2025/reg/all)

## Pressure calibration trials

The roster replay also accepts a protection offset for the two higher-sensitivity arms. A positive offset lengthens engagement at every rating gap, leaving the stronger response to matchup ratings in place. The unchanged 1.0× arm supplies the same comparison for every run. Trials track scrambles separately so the sack rates and spreads can also use attempts plus sacks.

Run the grid at 0, 2, 4 and 8 points of protection offset. For each multiplier, choose the offset that minimizes the larger absolute change in the two attacks' development pressure rates. Use the independent leagues to check both attacks after making that choice.

The three new offsets covered 3,428,352 standardized dropbacks on the same `c0100fe0` engine. The four-point summary reproduced byte for byte, including its raw result digest. Every offset preserved the previous control rates. The development results selected four protection points at 1.5× and eight at 2.0×. At equal ratings these offsets lengthen contact by 5.3% and 11.0% respectively. [Offset grid and selected trials](pressure-offset-results.json)

| Selected trial | Independent attack | Mean pressure change | Mean sack-rate change | Change in sacks-allowed spread | Change in sacks-made spread |
| --- | --- | ---: | ---: | ---: | ---: |
| 1.5×, +4 | Quick game | +0.23 pp | +0.15 pp | +0.14 pp | −0.12 pp |
| 1.5×, +4 | Spread vertical | +0.51 pp | +0.16 pp | +0.56 pp | −0.18 pp |
| 2.0×, +8 | Quick game | +0.48 pp | +0.19 pp | +0.20 pp | +0.10 pp |
| 2.0×, +8 | Spread vertical | +0.92 pp | +0.28 pp | +0.84 pp | +0.35 pp |

The offset reduced the 2.0× Spread vertical pressure increase from 2.94 to 0.92 points. Both selected trials retained a wider spread in sacks allowed, and the 2.0× trial also widened sacks made in both attacks. The trial still raised held-out pressure in each attack compared with the unchanged 1.0× control. The released front rotation and pressure refit are the next test of how these effects carry over to games.

## Full-season comparison

Compile the [shared season observer](https://github.com/MPags02/sunday-personnel/tree/codex/323-longitudinal-sack-rate/Tools/Experiments/SacksAcrossSeasons) against each exact engine in separate scratch paths. The control is the released refit. The candidate adds the duel-clock patch on the same release. Run one opening season per seed with the GM passive. The comparison checks fixture identities, years, opening starter IDs and coaches' schemes. It derives defensive pass attempts faced from the opponent's archived box scores, then reports official sack rates, the spread across offenses and defenses, and points per club-game.

```sh
study=$PWD/Tools/Experiments/PassRushSensitivity
SWIFT_DETERMINISTIC_HASHING=1 "$control_probe" 1 32601 32602 32603 32611 32612 32613 > "$scratch/control.jsonl"
SWIFT_DETERMINISTIC_HASHING=1 "$candidate_probe" 1 32601 32602 32603 32611 32612 32613 > "$scratch/candidate.jsonl"
python3 "$study/compare_seasons.py" "$control_revision" "$candidate_revision" \
    "$scratch/control.jsonl" "$scratch/candidate.jsonl" "$scratch/season-comparison.json"
```

## Reproduce

```sh
study=$PWD/Tools/Experiments/PassRushSensitivity
engine=/absolute/path/to/engine-checkout
scratch=/absolute/path/to/study-build
swift build --package-path "$engine" -c release --target PersonnelCore \
    --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build --package-path "$engine" -c release --scratch-path "$scratch" --show-bin-path)
swiftc -parse-as-library -O -I "$bin/Modules" "$study/main.swift" \
    "$bin"/PersonnelCore.build/*.swift.o -o "$scratch/pass-rush-sensitivity"
"$scratch/pass-rush-sensitivity" "$(git -C "$engine" rev-parse HEAD)" > "$scratch/results.json"
swiftc -parse-as-library -O -I "$bin/Modules" "$study/roster-replay.swift" \
    "$bin"/PersonnelCore.build/*.swift.o -o "$scratch/pass-rush-roster-replay"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/pass-rush-roster-replay" \
    "$(git -C "$engine" rev-parse HEAD)" > "$scratch/roster-results.json"
python3 "$study/summarize_rosters.py" "$scratch/roster-results.json" "$scratch/roster-summary.json"
for offset in 2 4 8; do
    SWIFT_DETERMINISTIC_HASHING=1 "$scratch/pass-rush-roster-replay" \
        "$(git -C "$engine" rev-parse HEAD)" "$offset" |
        python3 "$study/summarize_rosters.py" /dev/stdin "$scratch/offset-$offset-summary.json"
done
python3 "$study/compare_offsets.py" "$scratch/offsets.json" \
    "$scratch/roster-summary.json" "$scratch"/offset-*-summary.json
```
