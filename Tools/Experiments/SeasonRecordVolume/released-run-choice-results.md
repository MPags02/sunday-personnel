# Season record volume after the released run decisions

The [completed career jobs](https://github.com/MPags02/sunday-personnel/actions/runs/47921481580) produced all 64 seasons and 17,408 regular-season games on each of the two newer engines. The [earlier kick-penalty run](https://github.com/MPags02/sunday-personnel/actions/runs/47892018827) supplies the same four seed and season series for the baseline. The report job had a one-character mismatch in its expected baseline commit. The [reconciled summary](released-run-choice-results.json) uses the four successful replay artifacts and the verified baseline. The workflow now checks the correct commit.

| Public engine | Attempts per club-game | Targets per club-game | Passing yards | Receptions | Receiving yards | Field goals | Total category-seasons |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| bf4a05a5, kick penalties | 33.03 | 32.08 | 1 | 4 | 2 | 13 | 20 |
| 549f3b67, scramble choice | 32.41 | 31.45 | 1 | 4 | 3 | 8 | 16 |
| d4230fb2, run-game response | 32.94 | 31.98 | 1 | 5 | 3 | 12 | 21 |

The four record columns count seasons above the issue's record thresholds. The current 21 category-season crossings are down from 81 in the original issue, with field goals still accounting for 12 of the 21.

Passing-yard leaders averaged 95.80 fewer yards after the scramble release, including 95.60 attributable to production per pass. The next release added 123.31 yards to leaders, with an efficiency contribution of +169.71 and an attempts contribution of −46.40. League attempts rose by 0.53 per club-game in that second comparison. The decomposition compares the season leader at the same seed and age, and a different player can lead after an engine change.

The results retain field-goal decision volume as the main remaining record-frequency concern and leave the receiving tail open for the usage work. Claude retains the corresponding kick-range and receiving-policy changes.
