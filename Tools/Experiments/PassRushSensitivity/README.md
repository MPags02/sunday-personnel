# Pass-rush sensitivity to the blocker and rusher ratings

This study isolates the duel in `Passing.resolve`. The quarterback, receivers, coverage and random draws are fixed within each attack. One set of matchups changes the protection score while holding rush at 70. The other changes rush while holding protection at 70. These are the effective matchup scores after the engine's positional weights. Changing the rusher can affect approach time as well as engagement time.

The study counts contact duration, time to threaten the pocket, threats by 2.5 seconds, pressures before the planned release, and sacks. Quick game and Spread vertical run the same draws independently. The single rusher has no blitz or protection help. The comparison holds the attack fixed and complements the separate #325 work on how coaches mix concepts in full games.

The game models movement to the quarterback after the blocker loses contact. ESPN's tracking-based pass block and pass rush win rates evaluate whether a block holds or is beaten within 2.5 seconds. The simulation's threat clock reports arrival at the pocket. An independent study of 153,138 NFL blocker–rusher interactions also accounts for double teams and matchup quality. These timing and denominator differences matter when using season win-rate ranges to evaluate the simulation. [ESPN Analytics season leaderboard](https://www.espn.com/nfl/story/_/id/46138675/2025-nfl-win-rates-top-teams-players-rankings-pass-run-block) · [Opponent-adjusted NFL study](https://wsb.wharton.upenn.edu/opponent-adjusted-evaluation-of-nfl-pass-blocking-and-pass-rushing-performance/) · [Issue #326](https://github.com/MPags02/sunday-personnel/issues/326)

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
```
