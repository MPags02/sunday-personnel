# Play-clock timeouts at half the current rate

The exact trial drops the ordinary offensive timeout probability by half on published `cc15086c`. The coach’s Adaptability still affects that chance. Two groups of 24 paired opening calendars cover 13,056 regular-season games per arm.

| Cohort | Points per club-game | Paired change [95% interval] | Club-seasons below 200 | Club-seasons below 236 | Weakest opening-offense quartile below 200 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Matched | 18.644 → 19.071 | +0.427 [+0.226, +0.623] | 96 → 90 | 174 → 163 | 65 → 57 |
| Held-out | 19.035 → 19.326 | +0.291 [+0.032, +0.559] | 90 → 90 | 160 → 151 | 60 → 64 |

Play-clock timeouts fell from 1.948 to 1.005 per club-game in the matched calendars and from 1.954 to 1.014 in the held-out calendars. Other timeouts charged on plays starting in the last two minutes of the second or fourth quarter rose from 1.275 to 1.565 and from 1.284 to 1.559. Coaches below 60 Adaptability still used about 1.33 play-clock timeouts per game. Coaches rated at least 80 used about 0.70–0.72.

The half-rate trial improved mean scoring in both cohorts. The held-out group still had 90 seasons below 200, four more from the weakest opening-offense quartile. The paired weakest-quartile change was +0.167 seasons per calendar with a 95% interval of −0.292 to +0.625. Keep the change on review while following the low-scoring clubs in [#123](https://github.com/MPags02/sunday-personnel/issues/123).

## Verification

All 32 clock, management and unchanged pressure tests passed. All four hosted calendar jobs passed. The timeout-usage reducer finished, and the scoring reducer then rejected the extra four reference JSON files in its input directory. Running the unchanged scoring reducer on the eight scored ledgers recovered the score report. The timeout reducer independently confirmed that the released arm matched all 48 pinned baseline calendars field for field apart from the added timeout chart. [Hosted trial](https://github.com/MPags02/sunday-personnel/actions/runs/48162141716)

| Cohort part | Trial ZIP artifact | SHA-256 |
| --- | ---: | --- |
| Matched first | 16221870984 | `8bf82a094e1467f1e3b90b39442b19d8b3dd160b500928667380e4c90aa2669e` |
| Matched second | 16220273846 | `9fd59bab21f399acb011421617e8591668e942b23267827249dd41f6ca6e20c2` |
| Held-out first | 16220805302 | `3f87fb33971814c8c2fc5054e4c9091b86477bb1733ab469d7a061570d3d3b36` |
| Held-out second | 16221402230 | `62730ce054936f3ef4c7cbd7d4304997436a97e70223b16e48872a935d86486f` |

The four reference ZIP IDs and digests are pinned in the workflow. Run `timeout-rate.py` with all 12 before, after and reference ledgers. Run `trade-batch-scoring.py --personnel` with only the eight before and after ledgers and the released and trial engine revisions. [Pinned observers and inputs](https://github.com/MPags02/sunday-personnel/tree/c0b75e8500013e8a5ebdc9947d6dbd31b4dc93ec/Tools/Experiments/ScoringAcrossTheLeague)
