# Fixed opening rosters for four low-scoring teams (#123)

The [completed replay](https://github.com/MPags02/sunday-personnel/actions/runs/47647238251) compared released `48907726` and `10686853`. Four teams were selected for large scoring declines into the under-200 group in the [full opening-season comparison](https://github.com/MPags02/sunday-personnel/blob/279817452ab09e6e331e6441fbc740342254f2b5/Tools/Experiments/ScoringAcrossTheLeague/released-personnel-scoring-results.md). Each had been in the bottom quartile of opening offensive grades on the older release. Freeze each team's earlier opening players and coaching plan along with its 17 fixtures and opponents. Replay eight identical new draws per fixture on both engines. The two earlier runs produced byte-identical results, and the comparison reconciles all 544 games per arm.

| Club and seed | Full-calendar points, earlier → latest | Fixed roster points/game, earlier → latest | Change in fixed roster points/game | 95% paired interval |
| --- | ---: | ---: | ---: | ---: |
| Golden Gate 814355 | 288 → 145 | 11.38 → 11.27 | −0.10 | −1.53 to +1.28 |
| Eastgate 815140 | 335 → 199 | 13.85 → 12.52 | −1.33 | −2.88 to +0.15 |
| Cedar Falls 913256 | 272 → 110 | 8.06 → 7.23 | −0.83 | −2.26 to +0.46 |
| Cypress City 914198 | 293 → 173 | 12.17 → 12.19 | +0.02 | −1.38 to +1.40 |
| Four selected teams | 1,188 → 627 | 11.36 → 10.80 | −0.56 | −1.27 to +0.13 |

Intervals resample the 17 paired fixtures within each selected team 10,000 times, retaining all eight draws in each sampled fixture. The pooled interval holds the four teams fixed. Because they were selected by their earlier measured declines, the sample describes these teams.

With the opening rosters fixed, early-down yards per snap moved from 3.66 to 3.64. Red-zone drives fell from 1.84 to 1.75 per game, and conversion fell from 479 of 1,003 (47.76%) to 446 of 951 (46.90%). Eastgate lost 0.20 red-zone drives per game even though its early-down gain rose by 0.09 yards per snap. Cedar Falls lost 0.10 red-zone drives per game and 7.34 points of touchdown conversion.

The original four calendar declines averaged 8.25 points per game. Under fresh matched draws on the frozen starting rosters the engine shift averaged 0.56 points per game. The frozen replay removes personnel changes, weekly availability and the original calendar's particular game draws. Track the actual weekly personnel and draws for these teams before assigning the remaining full-calendar difference to a football rule. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
