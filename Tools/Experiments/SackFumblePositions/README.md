# Sack-fumble recovery positions

The paired replay used eight fixed league rosters and schedules with 2,176 games per engine arm. Each game reconciled player fumbles, forced fumbles, lost fumbles and both types of recovery to the recorded events. The first four schedules served as the development sample and the other four as a holdout. Each share below uses plays with a recorded recovery as its denominator.

| Engine | Sack fumbles | Recovered | Offense | Offensive line | QB | Defensive line | Other defense | Other offense |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Released | 1253 | 1253 | 28.65% | 15.08% | 12.77% | 58.34% | 13.01% | 0.80% |
| Block positions | 1233 | 1233 | 18.41% | 2.19% | 16.22% | 67.23% | 14.36% | 0.00% |
| Established pocket front | 1228 | 1228 | 18.40% | 2.44% | 15.96% | 67.18% | 14.41% | 0.00% |
| Recorded sack wrap | 1246 | 1246 | 26.32% | 3.61% | 22.71% | 61.08% | 12.60% | 0.00% |
| Beaten blocker's pursuit | 1242 | 1242 | 27.29% | 4.75% | 22.46% | 60.14% | 12.56% | 0.08% |
| NFL, 2022–25 | 634 | 611 | 47.46% | 21.93% | 16.37% | 24.88% | 27.66% | 9.17% |

The NFL sample uses the first recovery on every regular-season sack with an offensive fumble. Eight plays had a second fumble. Twenty-three plays went out of bounds or had no recorded recoverer. Weekly roster groups identify the players' positions. The QB group includes 96 recoveries by the original fumbler and four by another QB. [Play-by-play fields](https://nflfastr.com/articles/stats_variables.html) · [Weekly roster fields](https://nflreadr.nflverse.com/reference/load_rosters_weekly.html)

The position-based race starts paired linemen from the existing pressure block path and starts uncharted players from their pocket slots. The offensive line's share fell from 15.08% on release to 2.19%. Using the established pocket front produced 2.44%. Both samples reproduced the drop. [Initial replay](https://github.com/MPags02/sunday-personnel/actions/runs/47493251552) · [Pocket-front replay](https://github.com/MPags02/sunday-personnel/actions/runs/47493522859)

Holding sack tacklers to the recorded wrap raised the offense's share to 26.32%. QBs accounted for most of the increase. Offensive linemen recovered 45 of 1,246 fumbles, or 3.61%. All three variants failed the existing 20,000-draw test that requires at least one teammate recovery and a change in recoverer when the available fielded players change. The targeted pressure checks passed. [Sack-wrap replay and tests](https://github.com/MPags02/sunday-personnel/actions/runs/47494200188)

Letting a beaten blocker start his pursuit when the block ends raised the offensive line to 59 of 1,242 recoveries (4.75%). Every game reconciled, and the existing engine recovered more than three times as many sack fumbles through an offensive lineman. [Blocker-pursuit replay and tests](https://github.com/MPags02/sunday-personnel/actions/runs/47494982145)

The review is held for the recovery regression. Any version advanced to release also needs the current free-rush approach from #399 and a fresh paired replay and focused test suite on public main. [Earlier source review](https://github.com/MPags02/sunday-personnel/commit/a5ea97e9dfacf6a226f96d565c45d8e27491d3eb)
