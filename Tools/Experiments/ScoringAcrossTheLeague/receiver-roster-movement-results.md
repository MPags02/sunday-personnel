# How the selected receiver rooms diverged (#123)

The [roster trace](https://github.com/MPags02/sunday-personnel/actions/runs/47669469108) matches all 136 original regular-season fixture IDs, opponents, and both scores. It also records the roster after each weekly team-building step, the kickoff depth and injury status, and the relevant league transactions. All four clubs were managed by rivals. They opened 2026 with the same six receivers on both engines, in the same order and with the same grades and injury status.

| Club | Earlier-engine acquisition absent on the later engine | Trade week | Grade at the earlier kickoffs | Healthy top-three appearances |
| --- | --- | ---: | ---: | ---: |
| Golden Gate | Kwame Nelson for its 2028 second-round pick | 4 | 79–80 | 12 of 14 |
| Eastgate | Edgar Morales for its 2029 second-round pick | 6 | 79–80 | 12 of 12 |
| Cedar Falls | Charles Foster for its 2029 first-round pick | 4 | 88 | 14 of 14 |
| Cypress City | Same receiver membership at every kickoff | — | — | — |

The three arrivals explain **38 of 41 earlier-only healthy top-three receiver slots** across the four calendars. The other three came from the shared opening rosters. Golden Gate's Rory Clay missed two such appearances after his later-engine move to injured reserve, and Cedar Falls' William Flores missed one after his later-engine release. A lower-depth receiver also arrived in Golden Gate as part of a kicker trade. The later engine signed a grade-53 receiver in Eastgate and a grade-64 receiver in Cedar Falls. Eastgate signed Jamal Russell on both engines, and his earlier-engine injured-reserve stint accounts for eight later-only kickoff slots. The stage and transaction records distinguish acquisitions from injured-reserve changes and players already on the opening roster.

| Club | Before the earlier trade, earlier vs later points per game | From the trade week, earlier vs later points per game |
| --- | ---: | ---: |
| Golden Gate | 16.00 vs 12.67 (3 games) | 17.14 vs 7.64 (14 games) |
| Eastgate | 19.80 vs 11.40 (5 games) | 19.67 vs 11.83 (12 games) |
| Cedar Falls | 13.67 vs 12.67 (3 games) | 16.50 vs 5.14 (14 games) |

The before-and-after scores describe the actual calendars. The [matched receiver replay](weekly-receiver-input-results.md) supplies the scoring estimate for each whole receiver membership change. Individual trade effects need their own same-fixture comparison. Cypress City's 293 → 173 point decline occurred with unchanged receiver membership, so these trades explain a specific part of the selected low-scoring tail. The transaction trace keeps the actual trade prices available for the separate [rival trade work](https://github.com/MPags02/sunday-personnel/issues/387).

Run [receiver-roster-movement.py](receiver-roster-movement.py) with [the original score controls](receiver-roster-controls.json), the earlier artifact's JSON, and the later artifact's JSON. The paired analysis verifies the actual score and stage files before reporting any roster differences.
