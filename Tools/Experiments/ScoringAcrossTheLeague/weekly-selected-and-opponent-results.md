# Separating the low-scoring clubs from their weekly opponents (#123)

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47650186091) verified all original scores on both historical releases and played 1,048 scored fixtures across the crossed arms. It varies four inputs independently: engine revision, the selected club's kickoff roster and plan, the opponent's roster and plan, and the game seed. Five of the 68 fixtures had a player in both rosters when crossed, so the four-factor comparison uses the same remaining 63 fixtures in all 16 arms. The unchanged matchups verify the original scores for all 68. [Previous two-team comparison](https://github.com/MPags02/sunday-personnel/blob/849798719376c00a8f21b6c3b29501813203b775/Tools/Experiments/ScoringAcrossTheLeague/weekly-matchup-scoring-results.md)

| Club | Matched fixtures | Earlier → latest points | Engine | Selected club | Opponent | Game seed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Golden Gate | 16 | 275 → 142 | −7.25 | −116.08 | −4.25 | −5.42 |
| Eastgate | 15 | 284 → 162 | −61.67 | −36.17 | −20.83 | −3.33 |
| Cedar Falls | 17 | 272 → 110 | −42.25 | −100.75 | −13.08 | −5.92 |
| Cypress City | 15 | 277 → 154 | −15.25 | −67.92 | −24.92 | −14.92 |
| All four, points per game | 63 | 17.59 → 9.02 | −2.01 | −5.09 | −1.00 | −0.47 |
| 95% paired interval, points per game | | | −3.27 to −0.70 | −6.17 to −4.04 | −2.08 to +0.11 | −1.38 to +0.40 |

Contributions average the marginal change across all 24 swap orders. Intervals resample matched weeks within the four selected clubs 10,000 times while retaining every crossed result in each sampled week. The selected teams' weekly inputs account for about 59% of their 8.57-point-per-game decline. They account for 0.67 of the 0.84-yard decline on early downs and 0.68 of the 1.02 fewer red-zone drives per game.

In Golden Gate's 16 matched fixtures, one 88-grade quarterback occupied the first healthy depth-chart slot on the earlier release. The same quarterback held it six times on the latest release. Three quarterbacks held the latest slot and their average grade was 74.38. Cypress City's corresponding grade fell from 71.00 to 64.93, while Cedar Falls' grade moved from 73.06 to 72.65 despite a large own-team effect. The four clubs kept the same offensive scheme labels. The kickoff depth snapshot describes available personnel. The next replay should isolate quarterback availability and the rest of the offensive unit before proposing any change for the full seed cohorts. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
