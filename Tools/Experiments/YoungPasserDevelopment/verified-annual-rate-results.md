# Half-rate quarterback development in full careers

Halving positive annual passing-trait gains for quarterbacks aged 22–24 slightly increased their measured age-to-age improvement in the full-career trial. Average gain moved from +0.274 to +0.292 ANY/A, a difference of +0.018 with a six-career resampling interval of −0.144 to +0.203. The number of qualifying pairs fell from 122 to 80, and league efficiency fell as sacks rose. Keep this setting outside the release queue. [Hosted trial and report](https://github.com/MPags02/sunday-personnel/actions/runs/48054573232)

| Measure | Control | Half positive annual gains | Change |
| --- | ---: | ---: | ---: |
| Young pairs with at least 200 attempts in both seasons | 122 | 80 | −42 |
| Mean ANY/A gain at ages 22–24 | +0.274 | +0.292 | +0.018 |
| Same-club opening QB1 pairs | 93 | 54 | −39 |
| Mean ANY/A gain among same-club opening QB1s | +0.261 | +0.400 | +0.138 |
| Qualifying rookies per season | 1.278 | 1.167 | −0.111 |
| Rookie ANY/A | 4.642 | 4.940 | +0.298 |
| Veteran ANY/A | 5.865 | 5.726 | −0.139 |
| Veteran minus rookie ANY/A | 1.223 | 0.786 | −0.437 |
| Season completion percentage standard deviation | 5.378 | 5.419 | +0.041 points |
| Adjacent-season ANY/A correlation | 0.518 | 0.500 | −0.018 |
| League ANY/A | 5.730 | 5.622 | −0.107 |
| League sack rate | 6.636% | 6.912% | +0.276 points |

The trial changes only the positive annual gains in power, technique and awareness for the selected ages. Both arms use the published iPhone release plus the same four development patches in hosted scratch. The six opening seasons match before the first annual change. Each arm covers 54 seasons and 14,688 regular-season games. [Engine setup and analysis](https://github.com/MPags02/sunday-personnel/commit/afbdf4d2ef52d81e8d17be2f6e21b7e5b34879f3)

| Seed | Control pairs | Control gain | Trial pairs | Trial gain |
| ---: | ---: | ---: | ---: | ---: |
| 39011 | 21 | +0.222 | 16 | +0.150 |
| 39013 | 23 | +0.027 | 15 | −0.093 |
| 39017 | 21 | +0.446 | 11 | +0.182 |
| 39019 | 26 | +0.334 | 16 | +0.702 |
| 39023 | 18 | +0.166 | 11 | +0.300 |
| 39029 | 13 | +0.548 | 11 | +0.532 |

The threshold selected fewer young quarterbacks in all six trial careers. Only 31 seed, season and player-ID keys qualify in both arms. Those keys describe overlap in the recorded samples. Generated players may differ as the careers diverge. The same-club starter difference also has a wide resampling interval of −0.161 to +0.407 ANY/A. The earlier fixed-fixture study lowered the selected starters' efficiency by 0.276 ANY/A when their opportunities held steady. The full-career trial measures the result after teams change their players, starts and attempts. [Fixed-fixture result](https://github.com/MPags02/sunday-personnel/blob/233d6e3e2719e13659f8099684036015249cfccc/Tools/Experiments/YoungPasserDevelopment/verified-fixed-growth-results.md)

## Verification

The original aging, development and pressure gate passed all 19 tests. All four artifact digests matched. The archived reducer reproduced the report byte for byte. The independent check matched every passing line to its dropback film, recomputed the table and generated the intervals using 8,000 paired resamples of whole careers. [Core gate](https://github.com/MPags02/sunday-personnel/actions/runs/48054573232/job/147436638727) [Run artifacts](https://github.com/MPags02/sunday-personnel/actions/runs/48054573232#artifacts)

| Artifact | SHA-256 |
| --- | --- |
| 16167953695 | 42453ef122d8ae3daeb70c723634634357de56a83d5b8ce065782f91c95cdc21 |
| 16168091583 | bf3f405ea7c0d84d8c3667ed00bb841b67ce5d35ba24033d1f8052aa3955f1a2 |
| 16168578945 | 106f3bd72422ea1bdcf547b9d3cc028bba1110d6bb86ca6254636b8098a17d23 |
| 16170347358 | 8279731f1d530164aa643a12b37e614fc1b4ba5f9ecef411a0db8bf2c5541522 |
