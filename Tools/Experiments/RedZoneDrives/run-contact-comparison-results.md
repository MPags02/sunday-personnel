# Red-zone results with the existing run-contact review (#386)

The [hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47658697901) replays the established six seeds and four seasons and matches all 6,528 game slots in each arm. The candidate is Claude's existing [run-contact product delta](https://github.com/MPags02/sunday-personnel/commit/e3b5153baa4680aa829dd05ed56767c31c0a0062) on the established red-zone base. Its two product files carry the exact changed lines. [Both unchanged pressure suites](https://github.com/MPags02/sunday-personnel/actions/runs/47658697901/job/146111020620) passed before the replay. The separate #380 test reconciliation remains with Claude.

| Measure | Control | Existing run-contact change | Paired difference [95% interval] |
| --- | ---: | ---: | ---: |
| Red-zone drives reaching the 20 that scored a touchdown | 22,606/39,100 (57.82%) | 21,765/38,304 (56.82%) | −0.99 pp [−2.19, +0.20] |
| Drives with a snap inside the 20 that scored a touchdown | 22,552/37,953 (59.42%) | 21,680/37,083 (58.46%) | −0.96 pp [−2.18, +0.28] |
| Rushing touchdowns per drive reaching the red zone | 10,337/39,100 (26.44%) | 9,650/38,304 (25.19%) | −1.24 pp [−1.78, −0.72] |
| Completion touchdowns per drive reaching the red zone | 11,740/39,100 (30.03%) | 11,562/38,304 (30.18%) | +0.16 pp [−0.77, +0.94] |
| First-down designed carries scoring from the 6–10 | 980/6,182 (15.85%) | 1,086/5,978 (18.17%) | +2.31 pp [+0.66, +3.55] |
| First-down designed carries from the 6–10 gaining zero or fewer yards | 1,191/6,182 (19.27%) | 1,397/5,978 (23.37%) | +4.10 pp [+2.33, +5.99] |
| Points per club per game | 20.34 | 20.12 | −0.22 [−0.46, +0.01] |

Intervals pair the arms and resample whole four-season careers 10,000 times. The two drive-level touchdown intervals include zero. The first-down conversion difference survives standardization for starting yard and yards to go. In the same eight cells, on the control's mix, the NFL rate is 11.01%, the control is 15.86%, and the candidate is 18.21%. [Exact-yard reference](first-down-carry-conversion-results.md)

The extra first-down touchdowns come from handoffs. Ordinary handoffs move from 810/5,562 (14.56%) to 959/5,453 (17.59%), while designed quarterback keeps fall from 132/310 to 76/225. Among plays with a charted first contact and no recorded escape, the touchdown count rises from 49 to 215 and the rate from 1.02% to 4.59%. Touchdowns after an escaped contact move from 546 to 561, with nearly the same conversion rate. A play can reach the goal after contact without recording an escape. The code changes travel while wrapped along with pursuit after an escape, so the aggregate comparison does not isolate the cause of the change within that first-contact group.

Keep the separate #386 breakup in the release queue. The #380 change lowers the aggregate red-zone rushing touchdown rate and widens the first-down conversion gap from the 6–10 on this projection. The next red-zone diagnosis should compare the distance remaining at the first contact and how far a held runner travels on the same snap. [Issue #386](https://github.com/MPags02/sunday-personnel/issues/386)
