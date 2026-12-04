# Running back, linebacker and tight end impact

Issue [#327](https://github.com/MPags02/sunday-personnel/issues/327) follows up on the 75-to-92 player swaps in #321. The original issue report puts the linebacker effect near 0.68 yards per opposing carry. The running back and tight end comparisons also need to separate usage from the value of a carry or target.

## Isolated checks on `4dc1d670`

A matched calculation over 100,000 snapshots used the production linebacker contact equations with the same runner, lane, angle and fatigue in both versions. The 92 linebacker moved ordinary first contact 0.191 yards earlier and cut travel through a held wrap by 0.341 yards. With matched space and fatigue, escape probability fell 2.55 percentage points on zone carries and 5.95 points downhill. The climbing-block read started 0.200 seconds earlier. These changes apply at different stages. Only full games can establish how often the stages apply to the selected player and how the effects interact.

With otherwise equal 75-rated players, the production first-read selector kept exactly the same total attached tight end routes after the starter improved to 92. A single tight end gained none of those initial looks. In two-tight-end personnel the starter gained 8.682 percentage points of first reads at the other tight end's expense. The separate backfield check then gave tight ends a net 0.53 to 2.46 extra points of first-read share, depending on offensive scheme and personnel. The calculation used 100,000 matched draws for each scheme and personnel group. These are called reads. Target and catch effects depend on the ensuing coverage and progression.

The backfield route formula raises the first-read probability by 2.53 to 8.27 percentage points when the back alone rises from 75 to 92 and the called receiver holds at 75. That range is from max protection to quick game. The separate secondary-receiver formula can raise an eligible tight end's selection probability by another 20.4 points when the end's receiving fit alone improves by 17 points. Those effects depend on the actual route call and which players are eligible. The game comparison files first, second and outlet targets separately to measure their share of the result.

## Matched games

```sh
xcrun swiftc -frontend -interpret -O -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
  Tools/Experiments/PositionImpact/main.swift Sources/PersonnelCore/{Football,League}/*.swift -- 327 1
```

Pass a seed and optionally 1 to 17 fixtures. Each seed chooses one club and plays its actual calendar against generated opponents. The fixture, weekly schemes, opponent and game seed are matched across the 75 baseline, 92 upgrade and individual skill-group changes. The selected starter keeps the same ID, tendencies and stamina. The program reports scores and counts per fixture, including first reads, targets, carries, contact marks and climbing blocks.

Pipe the JSON rows from one or more seeds to `python3 Tools/Experiments/PositionImpact/summarize.py`. It matches each arm to its baseline fixture, reports wins per 17 games and the change in points, usage and rushing, and resamples whole calendar seeds for 95% intervals when there are at least two seeds. A one-fixture run checks the observer and has no interval.

PFF's 2019 top-ten positional averages were 0.217 WAR for running backs, 0.276 for linebackers and 0.343 for tight ends over a 16-game season. Treat those figures as an external reference for plausible scale. The game study compares a 92 starter with a 75 starter and estimates that specific ratings upgrade. A simulated WAR estimate would also need a replacement-level control. Use the matched carry results from #314 for the separate comparison of rushing yards. [PFF positional WAR](https://www.pff.com/news/draft-why-positional-value-matters-in-the-nfl-draft) · [PFF methodology](https://www.pff.com/war).
