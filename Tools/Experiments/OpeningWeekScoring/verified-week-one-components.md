# Week 1 scoring under the Adaptability revision's three components

The eight combinations replay the same 48 Week 1 calendars. For every calendar, all-off reproduces the redesign predecessor and all-on reproduces Adaptability, including the exact scores of all 768 games at each endpoint. Effects average the increment over the six possible component orders. Intervals resample whole calendars.

## Matched

| Component | Points per club-game [95% interval] |
| --- | ---: |
| Play-clock timeouts | -0.571 [-1.210, +0.070] |
| Fourth-down and try decisions | -0.027 [-0.249, +0.204] |
| Offensive installation | +0.000 [+0.000, +0.000] |
| All three | -0.598 [-1.286, +0.065] |

| Recorded decisions per club-game | All off | All on |
| --- | ---: | ---: |
| Play-clock timeouts | 0.000 | 1.952 |
| Fourth-down tries | 1.408 | 1.451 |
| Two-point tries | 0.105 | 0.109 |

## Held-out

| Component | Points per club-game [95% interval] |
| --- | ---: |
| Play-clock timeouts | -1.346 [-2.059, -0.646] |
| Fourth-down and try decisions | -0.023 [-0.173, +0.135] |
| Offensive installation | +0.000 [+0.000, +0.000] |
| All three | -1.370 [-2.107, -0.661] |

| Recorded decisions per club-game | All off | All on |
| --- | ---: | ---: |
| Play-clock timeouts | 0.000 | 1.947 |
| Fourth-down tries | 1.417 | 1.419 |
| Two-point tries | 0.137 | 0.111 |


## Findings and verification

Play-clock timeouts account for 0.571 of the 0.598-point matched decline and 1.346 of the 1.370-point held-out decline. The matched timeout interval spans zero. The held-out interval stays below zero. The combined fourth-down and try rules have substantially smaller estimates in both cohorts. Offensive installation has a zero estimated effect on these opening careers.

This experiment isolates the mechanisms on the historical Adaptability revision and the tested Week 1 schedules. The current engine includes later coaching changes. The verified report supports investigating the timeout rule there before proposing a gameplay change.

Recovered the hosted report byte for byte and recomputed the timeout effects independently from the raw scores. The two control ZIPs, four scenario ZIPs and hosted report ZIP all match the pinned checksums. [Hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/48152856707) [Observer and reducer](https://github.com/MPags02/sunday-personnel/tree/ecc280f068c1c851884f3c24317dd956a85b58f5/Tools/Experiments/OpeningWeekScoring)

| Artifact | ID | ZIP SHA-256 |
| --- | ---: | --- |
| stage-redesign | 16210926693 | `2faa2c4d209d5b3a97868331884e2b1c354178ea6cc60330f344c883bdc64b02` |
| stage-adaptability | 16209113181 | `723cfb3224b82bcb5da91c2ff301bcfe2f99d1f7cf8a12170102876b5c8c0240` |
| components-matched-first | 16211188923 | `d8e5500b473b9619d4079bffdcec190a236727956e7ce71c491a2287e57f7a8c` |
| components-matched-second | 16212850227 | `631d5a690d7c29d1a2cd972a8b816eff58b709bcc4f004932079ec14d707d04d` |
| components-heldout-first | 16212475663 | `01eac7df760af9cf19e9909b738bb060ef594ec51a146a6386017034b2295124` |
| components-heldout-second | 16212930103 | `ca621a619ebb518e7bf6635670a6fa37f67e92148a8be3e34bf8bde61aff7ffe` |
| Hosted summary | 16212112724 | `02a9cf11c15c7636996ee9d41cf4b6a860ca0aeb616a5df3e5161338df4a657d` |
