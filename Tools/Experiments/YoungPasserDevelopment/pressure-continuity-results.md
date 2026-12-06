# How often young passers turn pressure into sacks (#390)

The [released-engine film replay](https://github.com/MPags02/sunday-personnel/actions/runs/47663100979) covers the same six careers, 54 full seasons, and 14,688 regular-season games as the [earlier release replay](https://github.com/MPags02/sunday-personnel/actions/runs/47652104836). Each passer-season matches the previous official attempts, completions, passing yards, touchdowns, interceptions, sacks, and sack yards. All 80 age-22–24 pairs with 200 or more attempts in both years match the earlier report.

In charted dropbacks, pressure exposure moved from **32.45% to 30.92%**, and the share of pressures ending in sacks moved from **22.12% to 19.81%**. All charted sacks carried the pressure flag in this sample.

| Charted dropbacks | Pairs | Earlier to later sack rate | Contribution from exposure change | Contribution from sacks per pressure |
| --- | ---: | ---: | ---: | ---: |
| All | 80 | 7.45% → 6.47% | −0.29 pp [−0.69, +0.01] | −0.68 pp [−1.02, −0.44] |
| First and second down | 80 | 7.23% → 6.21% | −0.28 pp [−0.66, +0.02] | −0.74 pp [−0.98, −0.57] |
| Third or fourth down, 7+ yards to go | 80 | 8.84% → 8.06% | −0.03 pp [−0.52, +0.31] | −0.75 pp [−1.47, −0.02] |
| Deep first read | 80 | 17.67% → 15.30% | −0.35 pp [−0.80, +0.15] | −2.02 pp [−2.81, −1.17] |
| All, opened both seasons at QB1 for the same club | 63 | 7.35% → 6.40% | −0.25 pp [−0.65, +0.03] | −0.69 pp [−0.95, −0.53] |
| All, following a non-rookie season | 69 | 7.66% → 6.72% | −0.26 pp [−0.67, +0.06] | −0.68 pp [−0.99, −0.42] |
| All, excluding scrambles from the denominator | 80 | 7.79% → 6.77% | −0.35 pp [−0.83, +0.00] | −0.67 pp [−0.97, −0.45] |

Dropbacks include attempts, sacks, and scrambles unless indicated. Throwaways that count as attempts remain in attempts. Spikes and snaps with unavailable pressure flags are tracked separately and excluded from this split. For each pair the calculation swaps one rate at a time, averages both replacement orders, and verifies the contributions sum to the observed change. Rows average passer-year pairs equally. Intervals resample full simulated careers 6,000 times.

Lower sack conversion accounts for about 70% of the 0.97-point charted sack-rate drop. Lower exposure accounts for the other 30%, with a 95% interval that includes zero. The largest signal is on deep first reads. The [ANY/A split](components-results.md) found that raw sack frequency and lost yards together explain 0.107 of the 0.288 growth gap with the 2011–24 NFL cohort. This film audit uses simulated pressure flags. Its remaining-pressure comparison still mixes protection, play calls, pressure timing, and quarterback choices, so those mechanisms need a matched-settings replay to distinguish them. An NFL pressure comparison would require compatible snap-level charting.

[pressure-continuity-results.py](pressure-continuity-results.py) takes the directories of previous aggregate and new film JSONL artifacts. [Issue #390](https://github.com/MPags02/sunday-personnel/issues/390)
