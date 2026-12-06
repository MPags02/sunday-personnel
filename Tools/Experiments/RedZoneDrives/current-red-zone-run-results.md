# Red-zone passing and designed runs on the current queue projection (#386)

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47646682782) compared the projected release slot at `ec4f0f52` before the short end-zone breakup and `10d24075` after. Each arm used the six original seeds for four seasons, or 6,528 games. All 24 paired seed-seasons and touchdown types reconciled. The [focused check](https://github.com/MPags02/sunday-personnel/actions/runs/47646682782/job/146073145982) passed all 20 tests, including both unchanged pressure references.

| Measure | Before | With breakup | Pooled change |
| --- | ---: | ---: | ---: |
| Touchdowns per red-zone visit | 22,429 / 38,711 (57.94%) | 22,606 / 39,100 (57.82%) | −0.12 pp |
| Touchdowns per visit with a red-zone scrimmage snap | 22,379 / 37,508 (59.66%) | 22,552 / 37,953 (59.42%) | −0.24 pp |
| Completion touchdowns per red-zone visit | 11,842 / 38,711 (30.59%) | 11,740 / 39,100 (30.03%) | −0.57 pp |
| Touchdowns on plays charted as runs per visit | 10,032 / 38,711 (25.92%) | 10,337 / 39,100 (26.44%) | +0.52 pp |
| End-zone completions from the 1–5 | 3,280 / 5,447 (60.22%) | 3,203 / 5,658 (56.61%) | −3.61 pp |
| End-zone completions from the 6–10 | 1,475 / 2,587 (57.02%) | 1,397 / 2,620 (53.32%) | −3.70 pp |

A paired bootstrap over six careers used 10,000 resamples. The 95% intervals were −1.02 to +0.70 points for touchdowns per visit, −1.02 to +0.50 for visits with a red-zone snap, and +0.15 to +0.92 for touchdowns on plays charted as runs per visit. The short end-zone completion changes remained clear at both distances, with intervals of −4.99 to −2.53 and −7.31 to −0.67 points. [Earlier paired replay and reference definitions](https://github.com/MPags02/sunday-personnel/blob/73dd4ae658f651c9ee5afb4f8fab398e3c30428c/Tools/Experiments/RedZoneDrives/post-refit-queued-breakup.md)

## Designed carries by starting yard line and down

These attempts use the game's rushing classification for handoffs, option carries and sneaks. The table gives the touchdown rate on those carries. The aggregate carries and touchdowns come from the identical down-level rows in the replay.

| Yards from goal | Carries | Touchdowns | First-down rate | Second-down rate | Third-down rate | Fourth-down rate |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 4,836 → 5,079 | 2,922 → 3,019 | 59.55% → 59.59% | 60.68% → 59.41% | 62.96% → 58.03% | 57.60% → 61.85% |
| 2–5 | 11,600 → 11,708 | 4,302 → 4,354 | 35.96% → 36.54% | 37.80% → 37.10% | 38.94% → 39.35% | 35.46% → 36.00% |
| 6–10 | 11,253 → 11,479 | 1,698 → 1,788 | 15.78% → 15.85% | 14.72% → 16.03% | 14.48% → 13.78% | 6.85% → 11.39% |
| 11–20 | 23,547 → 23,732 | 1,100 → 1,164 | 4.81% → 5.32% | 4.85% → 4.82% | 3.88% → 3.56% | 2.95% → 3.92% |

The patched arm logged 7,373 of its 10,325 charted designed-run touchdowns from the 5 or closer (71.41%). The chart shows 303 more designed-run touchdowns overall, including 239 from the 10 or closer. Carries from the 1 increased by 243 while their touchdown rate fell from 60.42% to 59.44%. These are full-game outcomes after the engines reach different possession states. The next rushing comparison should match down and starting yard line, and measure both carry selection and conversion. The queued breakup addresses short end-zone completions. Keep the wider rushing investigation open. [Issue #386](https://github.com/MPags02/sunday-personnel/issues/386)
