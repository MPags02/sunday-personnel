# Red-zone carry selection and touchdown conversion (#386)

The [hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47649240931) uses 6,528 simulated games on the queued end-zone-breakup projection and 1,087 regular-season games from the 2021–24 [nflverse play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp). All 24 simulated season records exactly reproduced the [previous run](https://github.com/MPags02/sunday-personnel/blob/539c30ee825550ecb227b00cffeb53b836bfb408/Tools/Experiments/RedZoneDrives/current-red-zone-run-results.md) after removing the new opportunity counts. The comparison counts labeled designed carries and dropbacks, including scrambles among dropbacks, with kneels, spikes, tries and nullified plays excluded. Fourth-down percentages describe plays where the offense ran or dropped back.

| Yards from goal | Designed carry share, NFL → simulation | Touchdowns per designed carry, NFL → simulation | Rushing TDs per 100 eligible snaps, NFL → simulation |
| --- | ---: | ---: | ---: |
| 1 | 71.89% → 80.98% | 57.53% → 59.44% | 41.36 → 48.13 |
| 2–5 | 47.97% → 56.26% | 32.26% → 37.19% | 15.48 → 20.92 |
| 6–10 | 44.03% → 45.56% | 11.74% → 15.58% | 5.17 → 7.10 |
| 11–20 | 42.59% → 41.64% | 4.69% → 4.90% | 2.00 → 2.04 |
| All eligible snaps | 45.99% → 47.59% | 17.36% → 19.86% | 7.99 → 9.45 |

The matched comparison groups down, distance to the goal and yards to go. Thirty-six situations have a designed carry in both datasets and cover 20,227 of 20,250 NFL snaps and 109,184 of 109,273 simulated snaps. In those groups, the simulator scores 1.461 more rushing touchdowns per 100 eligible snaps. Averaging over all six orders for changing the snap distribution, run selection and run conversion attributes −0.450 touchdowns to the mix of situations, +0.986 to more designed runs, and +0.925 to better conversion on those runs.

From the 2–5, simulated teams choose a designed run on 59.21% of eligible second downs and 37.37% of eligible third downs, versus 48.74% and 24.04% in the NFL. From the 6–10, first-down carry selection is similar at 60.60% and 61.33%, while carry touchdown conversion is 15.85% and 10.94%. Test a focused goal-to-go choice change in the 2–5 band against the same state, and investigate short-field conversion separately. The queued passing breakup has its own verified result. [Issue #386](https://github.com/MPags02/sunday-personnel/issues/386)
