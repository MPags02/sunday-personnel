# Verified contract-market fields in V8 warm saves

On Apple Silicon, the V8 engine reopened and advanced the same generated career from week one to week two at seasons 1 and 30. The restored careers matched their pre-save values. For each season, the backup matched the previous primary file. Both logical career digests and the 41-row live-field table also matched the earlier independent run. [Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/48265122668/job/148168465829) · [Earlier live-field report](https://github.com/MPags02/sunday-personnel/blob/cbc7334586b5f0c20d6b480b1919be98f6e8b660/Tools/Experiments/WarmSaveFootprint/verified-live-fields.md)

| Contract-market field | Season 1 independent bytes | Season 30 independent bytes | Change |
| --- | ---: | ---: | ---: |
| Signing reports | 70,587 | 596,945 | +526,358 |
| Free agents | 40,656 | 134,206 | +93,550 |
| Fifth-year option decisions | absent | 39,526 | +39,526 |
| Last-season production | 663,462 | 682,554 | +19,092 |
| Entire market | 1,313,206 | 3,032,970 | +1,719,764 |

The signing dictionary grew from 381 to 5,010 players. Current consumers use these reports for bidding, trade value, option eligibility, payroll recovery, and Last Free Agency in the player contract screen. A storage change must keep those records available. The independent encoding uses a fresh plist object table for each field. The field sizes are serialized byte counts, and their changes cannot be added to explain the entire market.

The follow-up measures how many reports still cover players in the active, reserve, waiver or free-agent pools. It measures hypothetical partitions using the entire market and live payload as well as the separated report group. This tests whether both total bytes and the shared plist object table change. Scarce memory and load-time improvements still require a separate Apple measurement of any proposed save format.

All 42 contract-market field deltas reconciled independently. The generated saves were discarded on the runner. [Compact results artifact](https://github.com/MPags02/sunday-personnel/actions/runs/48265122668/artifacts/16279527601)

Archive SHA-256 `1e54841a611aba04797c3a7b50ee6e205740fcecfeb9dd392d11f37f2bbf824a`.
