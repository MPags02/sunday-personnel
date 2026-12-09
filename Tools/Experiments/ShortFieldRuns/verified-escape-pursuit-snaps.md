# Goal-line support after the first tackle is escaped

The candidate at c430e94b uses the fitted runner’s track to race a second defender after the original tackle is escaped. A defender who reaches that same track before the goal can attempt his own wrap. The trial targets runs starting from the 5 to the 9.

The paired runner used the same 34,560 input snaps per arm as the first trial. The published and candidate artifact ZIP and ledger hashes matched. The candidate ledger reproduced byte for byte on its repeat, and the pinned reducer reproduced the hosted summary byte for byte. Every measured first contact stayed the same. The 20,160 inputs starting outside the 5–9 were identical. [Paired replay](https://github.com/MPags02/sunday-personnel/actions/runs/48366279060/job/148528343168) · [First-contact trial](verified-matched-goal-line-snaps.md)

| Designed runs starting from the 5–9 | Published | Post-escape pursuit |
| --- | ---: | ---: |
| Official runs | 6,353 | 6,353 |
| Touchdowns | 1,226 (19.30%) | 837 (13.17%) |
| Touchdowns after an escaped fitted contact | 701 | 312 |
| No gain or a loss | 2,159 | 2,159 |
| Mean gain | 2.386 yd | 2.220 yd |

All 389 removed touchdowns came on handoffs after the runner escaped fitted contact. On 26 of those plays, the ball was still live short of the goal and the ledger recorded a fumble. No other plays changed fumble status. Eleven plays that had gained four yards ended earlier. The trial left all plays where the first fitted defender held the runner unchanged.

The matched snap inputs isolate the change in pursuit. They do not reproduce the distribution of field situations in real games. Evaluate mean gain, no-gain share, fumbles, touchdown rate and adjacent yard bands in the settled career replay before release placement. [Settled comparison method](verified-settled-short-field.md)
