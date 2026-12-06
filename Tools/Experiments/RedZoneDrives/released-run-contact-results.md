# Red-zone outcomes after the released run-contact change (#386)

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47696155219) compares the two adjacent public revisions [before](https://github.com/MPags02/sunday-personnel/commit/41a3b4031b35108ee158ceca44542eca518438d1) and [after](https://github.com/MPags02/sunday-personnel/commit/96003dbe0f017cf7c816241987679fc721e0b1c5) the run-contact release. The production delta is in FootballGame and RunRead. Each arm covers 6,528 regular-season games in the same six four-season careers. The first baseline career was repeated and all four reports matched byte for byte. Careers advance under their respective engine throughout.

| Measure | Before | Released | Paired difference [95% interval] |
| --- | ---: | ---: | ---: |
| Points per club-game | 20.99 | 20.90 | −0.09 [−0.34, +0.20] |
| Touchdowns per drive reaching the 20 | 23,741/40,770 (58.23%) | 23,139/40,359 (57.33%) | −0.90 [−1.47, −0.30] |
| Touchdowns per drive with a snap at the 20 or closer | 23,687/39,676 (59.70%) | 23,074/39,223 (58.83%) | −0.87 [−1.45, −0.28] |
| Touchdowns charted as runs per drive reaching the 20 | 10,553/40,770 (25.88%) | 10,192/40,359 (25.25%) | −0.63 [−0.90, −0.34] |
| Touchdowns charted as completions per drive reaching the 20 | 12,629/40,770 (30.98%) | 12,396/40,359 (30.71%) | −0.26 [−0.89, +0.30] |
| Designed carry share on eligible first downs from the 6–10 | 6,531/10,635 (61.41%) | 6,357/10,526 (60.39%) | −1.02 [−2.66, +0.47] |
| First-down designed carries from the 6–10 ending in a touchdown | 1,034/6,531 (15.83%) | 1,099/6,357 (17.29%) | +1.46 [+0.11, +2.86] |
| First-down designed carries from the 6–10 gaining zero yards or fewer | 1,306/6,531 (20.00%) | 1,439/6,357 (22.64%) | +2.64 [+2.07, +3.25] |
| Touchdowns after a charted first contact held on that carry subset | 24/5,057 (0.47%) | 219/5,006 (4.37%) | +3.90 [+3.49, +4.25] |

Differences are in percentage points for rates and points for scoring. Intervals resample whole four-season careers in 10,000 paired draws.

Touchdown conversion among drives with a snap at the 20 or closer fell by 0.87 points. The paired interval stays on the same side of zero. First-down carry conversion from the 6–10 rose by 1.46 points. Within that subset, conversion after a charted first contact held rose from 24/5057 to 219/5006.

Using the before-release mix across 8 common starting-yard and yards-to-go groups, the first-down carry touchdown rates are 15.82% before, 17.38% after and 11.09% in the 2021–24 NFL sample. These groups include 6,509, 6,341, 1,088 carries in the three sources, respectively. The NFL comparison uses official carry and yardage records. [NFL comparison](https://github.com/MPags02/sunday-personnel/blob/d5999068b57bd18b1dd239d040a45e3c60c77ea4/Tools/Experiments/RedZoneDrives/first-down-carry-conversion-results.md)

The first-down evidence locates the difference within actual game outcomes. The previous [same-snap wrap study](https://github.com/MPags02/sunday-personnel/blob/a9e51ddc94ed20e6ac3c1cb12c9b374f3f41e78e/Tools/Experiments/RedZoneDrives/held-wrap-results.md) separately measured finishing travel on its staging tree. Keep the independent passing breakup in its Mac release slot.

Run `release-run-contact-results.py BEFORE.jsonl RELEASED.jsonl NFL.json` with the two run artifacts and the earlier `near-goal-first-down-nfl` artifact to reproduce the table.
