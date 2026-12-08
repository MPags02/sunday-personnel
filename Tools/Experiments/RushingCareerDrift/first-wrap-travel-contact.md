# Where the first-wrap travel trial lost yards

Eight matched careers cover 48 regular seasons and 13,056 games per arm. The released engine is d4bd4074. The held a3cc2792 trial reduces the first fitted tackle's travel response to running-back power. Both arms use their observed handoffs and rosters. Intervals resample the eight paired careers.

| Yardage per handoff | Released season 1 | Released season 6 | Released change | Trial change | Additional trial change [95% interval] |
| --- | ---: | ---: | ---: | ---: | ---: |
| Yards per handoff | 3.933 | 3.683 | -0.250 | -0.373 | -0.123 [-0.2419, -0.0136] |
| Before first contact | 0.947 | 0.902 | -0.045 | -0.072 | -0.027 [-0.0605, +0.0125] |
| After held contact | 0.833 | 0.790 | -0.043 | -0.056 | -0.012 [-0.0358, +0.0119] |
| After escaped contact | 1.304 | 1.233 | -0.071 | -0.136 | -0.065 [-0.1021, -0.0244] |
| No first-contact record | 0.869 | 0.781 | -0.089 | -0.108 | -0.019 [-0.0892, +0.0505] |
| Contact with distance missing | -0.020 | -0.023 | -0.003 | -0.002 | +0.001 [-0.0025, +0.0042] |

| Component after escaped contact | Released change | Trial change | Additional trial change [95% interval] |
| --- | ---: | ---: | ---: |
| Frequency of recorded escapes per handoff | -0.032 | -0.080 | -0.048 [-0.0857, -0.0070] |
| Yards after each recorded escape | -0.038 | -0.056 | -0.017 [-0.0384, +0.0024] |

| Contact measure | Released season 1 | Released season 6 | Released change | Trial change | Additional trial change [95% interval] |
| --- | ---: | ---: | ---: | ---: | ---: |
| Contact depth recorded (%) | 89.529 | 89.974 | +0.444 | +0.706 | +0.262 [-0.1816, +0.6466] |
| First-contact depth (yards) | 1.058 | 1.003 | -0.055 | -0.088 | -0.033 [-0.0694, +0.0105] |
| Contact at or behind line (%) | 36.821 | 37.553 | +0.732 | +1.269 | +0.537 [-0.3260, +1.3014] |
| No first-contact record (%) | 5.912 | 5.526 | -0.385 | -0.599 | -0.213 [-0.5341, +0.0921] |

## Players on the recorded run snaps

The first three numeric columns split the released change into how the remaining original-roster players compare with the first season and how their replacements change the sixth-season mix. The original-player contrast includes who remained and how often they played.

| On-snap measure | Released change | Original-roster contrast | Sixth-season replacement mix | Original-roster sixth-season share | Trial change |
| --- | ---: | ---: | ---: | ---: | ---: |
| Running-back power | -0.302 | -0.516 | +0.214 | 54.0% | -2.188 |
| Running-back speed | -5.643 | -7.030 | +1.387 | 54.0% | -7.539 |
| Offensive line technique | +3.362 | +5.276 | -1.914 | 56.5% | +3.192 |
| Defensive tackle technique | +4.089 | +6.746 | -2.657 | 52.3% | +2.928 |
| Edge technique | +3.682 | +5.685 | -2.003 | 52.5% | +3.468 |
| Linebacker awareness | +5.710 | +7.839 | -2.129 | 49.0% | +5.900 |

The five yardage components reconcile to the observed total on every season in both arms. The released arm tabulates 605,302 handoffs and the trial tabulates 602,495. A contact-depth split assigns yardage by the recorded marker. It cannot isolate the direct mechanical effect of the travel change from different rosters, calls or play situations.

Input ZIPs are pinned by ID and SHA-256 in the reducer. [Released replay](https://github.com/MPags02/sunday-personnel/actions/runs/48110218533) [Held trial](https://github.com/MPags02/sunday-personnel/actions/runs/48112303004)

## Decision

The trial added 0.123 yards per handoff to the decline from season one to season six. Yardage after recorded escapes contributed 0.065 of that difference, of which 0.048 came from fewer recorded escapes per handoff. The earlier-contact contribution was smaller at 0.027 yards per handoff. The trial still increased the long-career decline and stays outside the release queue. The eight paired careers and both highlighted differences were independently reconciled from the original gamebook counts.
