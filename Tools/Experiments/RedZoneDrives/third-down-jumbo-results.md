# Third-down-only jumbo trial (#386)

The [three-way comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47655002590) uses six common four-season careers and 6,528 games per arm. The third-down trial halves the jumbo package's run bias on third-and-goal from the 2–5 during ordinary clocks in one-score games. The original trial also made that adjustment on second down. All 19 focused cases passed, including both pressure reference suites. [First trial](https://github.com/MPags02/sunday-personnel/blob/891b2459f18abe02a86c1cb4e8ee0635471f1d74/Tools/Experiments/RedZoneDrives/short-field-jumbo-results.md)

| Measure | Breakup control | Second and third | Third only | Third only vs control, 95% paired interval |
| --- | ---: | ---: | ---: | ---: |
| Ordinary third-and-goal jumbo dropbacks | 46.46% | 59.21% | 59.26% | +12.80 pp [−0.20, +24.66] |
| Third-down designed carries, 2–5 | 37.37% | 35.24% | 36.11% | −1.26 pp [−3.40, +0.68] |
| Rushing TDs per 100 eligible third downs, 2–5 | 14.71 | 14.23 | 13.96 | −0.75 [−1.43, −0.07] |
| TDs after a red-zone scrimmage snap | 59.42% | 59.18% | 59.56% | +0.14 pp [−0.44, +0.71] |
| TDs charted as runs per red-zone visit | 26.44% | 25.81% | 25.73% | −0.71 pp [−1.07, −0.34] |
| TDs on completions per red-zone visit | 30.03% | 30.31% | 30.82% | +0.80 pp [+0.19, +1.43] |
| League points per club-game | 20.34 | 20.07 | 20.26 | −0.08 [−0.44, +0.29] |

The intervals resample the same six careers in both arms 10,000 times. The third-down-only trial kept nearly the same jumbo dropback share as the broader trial. In the third-down-only version, completion touchdowns rose by nearly the same amount as touchdowns charted as runs fell. Overall red-zone conversion remained around 59.5% against 57.11% in the NFL scrimmage-visit reference.

Keep both jumbo trials outside the release queue and retain the original end-zone breakup in its slot. The remaining red-zone investigation should isolate carry conversion on matched downs and starting yard lines. The existing opportunity audit found 15.85% first-down designed carry conversion from the 6–10 against 10.94% in the NFL, with similar carry selection in that situation. [Matched carry audit](https://github.com/MPags02/sunday-personnel/blob/0dc0679000e619313bc8f179236d63797347b9d4/Tools/Experiments/RedZoneDrives/matched-carry-opportunities.md) · [Issue #386](https://github.com/MPags02/sunday-personnel/issues/386)
