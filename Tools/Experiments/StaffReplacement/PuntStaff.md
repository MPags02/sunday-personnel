# Should a club change its special teams coordinator?

Seven clubs made a different decision possible in the same two 2030 reviews. Each incumbent stayed. All alternatives were available and affordable at that review. For the counterfactual, only the special teams coaching instruction changes. Both variants play the actual subsequent 17 matchups with the same weekly rosters, field, opponent and 80 draws per fixture. The analyzed measure subtracts the game's field-position expectation from the actual net on every punt. Fixture differences carry equal weight. [Rival coordinator tenure](https://github.com/MPags02/sunday-personnel/issues/133)

| Club | Actual coach | Available alternative | Net yards/punt change, 95% fixture interval | Margin/game change, 95% fixture interval |
| --- | --- | --- | --- | --- |
| Bayou Port, 72843 | Beau Palmer | Benjamin Hernández | +0.79 (+0.47 to +1.14) | +0.29 (−0.18 to +0.86) |
| Cedar Falls, 72843 | Levi Holland | Benjamin Hernández | +0.27 (−0.03 to +0.56) | +0.16 (−0.54 to +0.87) |
| Atlantic Reach, 72843 | Benjamin Walden | Francisco Howard | −1.33 (−1.64 to −0.99) | −0.15 (−0.75 to +0.44) |
| Granite Coast, 51671 | Avery Fuller | Dallas Cameron | +0.48 (+0.14 to +0.86) | −0.39 (−0.76 to +0.02) |
| Magnolia Forge, 51671 | Tariq Malone | James Ellington | −1.33 (−1.77 to −0.88) | −0.45 (−1.16 to +0.32) |
| Mill Creek, 51671 | Marcus Joseph | James Ellington | −1.44 (−1.69 to −1.23) | −0.08 (−0.62 to +0.51) |
| Iron Harbor, 51671 | Jordan Greene | Dallas Cameron | +2.65 (+2.32 to +3.01) | +0.15 (−0.37 to +0.70) |

Bayou's unit ranked last, last and fifth-worst among teams with at least 35 punts in 2028–30. Three players handled its 107 punts in 2030, with 58, 36 and 13 apiece. The incumbent cost $909,000; the alternative cost $777,000. Magnolia had also finished in the bottom eight three years running. Its punter changed again heading into 2031, and the funded $605,000 alternative performed worse than $715,000 incumbent Tariq Malone. Cedar Falls lost Pablo Freeman after three seasons and punted with Ahmad Walden. The interview would therefore cover a different personnel situation. Iron Harbor retained its punter and ranked among the top four in all three years. A reliable present unit can also have an affordable alternative with stronger net field position.

Switching toward distance changed adjusted net favorably in these examples, including the top-ranked control. The model’s field-position incentives and other duties need separate scrutiny before equating a poor rank with a bad coach. All seven score-margin intervals include zero. A single alternative can accept only one job in a given spring.

Use the [ordinary checkout and Week 1 commands](README.md). Both 51671 and 72843 ran for five seasons. The `live` directory after the final advance is at 2031 Week 1. Build the revised `main.swift`. Use the pre-retention 2030 directory and that Week 1 directory with the club, candidate and sample count. In table order the inputs are `72843/8/238`, `72843/2/238`, `72843/4/237`, `51671/7/238`, `51671/11/237`, `51671/23/237` and `51671/1/238`. Use 80 draws for all. The JSONs in `punt-receipts` contain the relative field-position denominator, punting volume, inside-20 count, actual played scores and paired results. Run `punt_results.py` to reproduce the table.
