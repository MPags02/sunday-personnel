# Supporting personnel and the low-scoring tail (#123)

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47657676995) reproduced both scorelines in each of the 136 original fixture replays for Golden Gate, Eastgate, Cedar Falls and Cypress City. It then crossed earlier and later depth at offensive line, offensive skill positions (RB, WR and TE), defense and special teams, and the staff plan and return assignments. The later quarterbacks stayed fixed. Each earlier or later opponent and game draw stayed together. The all-later and earlier-support arms reproduce the per-fixture results and exclusions of the [quarterback replay](https://github.com/MPags02/sunday-personnel/blob/145d6f6579b41e807b5065f64cb91b06645a87cb/Tools/Experiments/ScoringAcrossTheLeague/weekly-quarterback-results.md). Six fixture contexts were excluded from the final comparison because at least one roster swap would duplicate a player.

| Engine | Opponent and draw | Fixtures | All later | All earlier support | Line contribution | RB/WR/TE contribution | Defense and special teams contribution | Staff contribution |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Earlier | Earlier | 64 | 10.98 | 16.36 | +0.01 | +2.99 [1.66, 4.28] | +1.77 | +0.61 |
| Earlier | Later | 66 | 10.71 | 13.82 | +0.32 | +2.38 [1.40, 3.38] | +0.22 | +0.18 |
| Later | Earlier | 64 | 9.97 | 12.56 | −0.38 | +2.74 [1.33, 4.14] | +0.19 | +0.05 |
| Later | Later | 66 | 9.15 | 14.52 | +0.98 | +2.80 [1.30, 4.29] | +1.25 | +0.34 |

Figures are points per club per game. Contributions average each group's marginal effect over all 24 orders of the four swaps. Brackets show 95% intervals from 6,000 paired resamples of weeks within each club. The four clubs were selected for recent scoring declines, so these intervals describe their calendars.

| Engine | Opponent and draw | Under 12 points, all later | Under 12 points, all earlier support | RB/WR/TE contribution to the change |
| --- | --- | ---: | ---: | ---: |
| Earlier | Earlier | 59.4% | 29.7% | −18.49 percentage points [−25.65, −11.07] |
| Earlier | Later | 60.6% | 43.9% | −12.12 points [−18.56, −5.81] |
| Later | Earlier | 70.3% | 51.6% | −14.45 points [−23.96, −4.95] |
| Later | Later | 68.2% | 45.5% | −12.12 points [−19.44, −4.42] |

The earlier skill groups contributed another 0.23–0.33 offensive touchdowns and 0.34–0.45 red-zone possessions per game, plus 0.21–0.43 yards per early-down snap. Their share of pressured dropbacks was 2.06–3.73 percentage points lower and sacks fell 0.90–1.42 points. Pressure figures reflect the changed play mix as well as outcomes, so the swap cannot isolate a pass-protection mechanism. The defense and special teams added scoring in the contexts with both an earlier engine and earlier opponents or both a later engine and later opponents. The offensive-line and staff intervals each include zero points in all four contexts. These selected-club swaps justify separating the three skill depth charts before making a league-wide gameplay change. [Issue #123](https://github.com/MPags02/sunday-personnel/issues/123)
