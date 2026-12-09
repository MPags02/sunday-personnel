# Season records across the published route-depth and rush-clock release

The four matched 16-season careers produced 17,408 regular-season games per engine. A crossing counts one category in one league season when at least one player exceeds its #436 threshold. The same calendar seeds and career ages were used on both engines.

| #436 threshold category | Before the rush release | After the rush release |
| --- | ---: | ---: |
| Passing yards | 0 | 5 |
| Receptions | 3 | 3 |
| Receiving yards | 1 | 9 |
| Made field goals | 7 | 14 |
| All crossings | 11 | 31 |

There were zero crossings in the four opening seasons on either engine. Of the 31 afterward, 25 occurred after season four. Three of the four careers had more crossings. The separately matched intermediate Build 6 market step, from `cc15086c` to `7b2b0ee4`, had 11 crossings on each side in the same categories.

The passing-yard leader averaged 560.88 additional yards across seasons. The paired arithmetic assigns 452.12 of those yards to production per attempt and 108.75 to attempt count. The receiving-yard leader gained 167.78 yards, with contributions of 106.11 from production per target and 61.67 from targets. The leading kicker made 1.45 more field goals. Attempt volume contributed 1.48 and conversion contributed −0.03. League field-goal attempts went from 1.905 to 1.976 per club-game. Conversion within each distance band moved by at most 0.6 percentage points.

The adjacent revisions `7b2b0ee4` and `88a531fe` include the route-depth, rush timing, protection and clock changes together. The comparison gives separate leads for passing efficiency and kick opportunities. A matched control on intermediate football revisions can establish which mechanisms caused the changes before proposing any tuning.

The [hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48298163206) reconciled archived play charts with the official totals on every simulated season. All eight adjacent ledger ZIPs, four [context ledger ZIPs](https://github.com/MPags02/sunday-personnel/actions/runs/48140099815) and the [report ZIP](https://github.com/MPags02/sunday-personnel/actions/runs/48298163206/artifacts/16283224609) passed SHA-256 checks. The original reducer regenerated both summaries byte for byte, and a separate count of the saved calendar rows matched every category and age group.

## Original adjacent-release result

Four matched 16-season careers cover 17,408 regular-season games on each engine.
The revisions span the route depth and rush-clock release and other intervening changes. The comparison measures their combined effect.
Each comparison pairs the same calendar seed and career age. The leading player can change between versions.
A crossing counts one category in one season when at least one player exceeds the issue's threshold.

| Calendar | Engine | Passing yards | Receptions | Receiving yards | Field goals | All crossings |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 64511 | 7b2b0ee4 | 0 | 2 | 0 | 2 | 4 |
| 64511 | 88a531fe | 0 | 1 | 1 | 7 | 9 |
| 64512 | 7b2b0ee4 | 0 | 1 | 0 | 0 | 1 |
| 64512 | 88a531fe | 2 | 2 | 3 | 4 | 11 |
| 64513 | 7b2b0ee4 | 0 | 0 | 0 | 2 | 2 |
| 64513 | 88a531fe | 3 | 0 | 3 | 2 | 8 |
| 64514 | 7b2b0ee4 | 0 | 0 | 1 | 3 | 4 |
| 64514 | 88a531fe | 0 | 0 | 2 | 1 | 3 |
| All | 7b2b0ee4 | 0 | 3 | 1 | 7 | 11 |
| All | 88a531fe | 5 | 3 | 9 | 14 | 31 |

| Career season | Engine | Seasons sampled | Passing yards | Receptions | Receiving yards | Field goals |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 7b2b0ee4 | 4 | 0 | 0 | 0 | 0 |
| 1 | 88a531fe | 4 | 0 | 0 | 0 | 0 |
| 2–4 | 7b2b0ee4 | 12 | 0 | 0 | 0 | 1 |
| 2–4 | 88a531fe | 12 | 0 | 1 | 1 | 4 |
| 5–8 | 7b2b0ee4 | 16 | 0 | 2 | 0 | 1 |
| 5–8 | 88a531fe | 16 | 2 | 0 | 1 | 2 |
| 9–12 | 7b2b0ee4 | 16 | 0 | 1 | 1 | 2 |
| 9–12 | 88a531fe | 16 | 2 | 1 | 6 | 5 |
| 13–16 | 7b2b0ee4 | 16 | 0 | 0 | 0 | 3 |
| 13–16 | 88a531fe | 16 | 1 | 1 | 1 | 3 |

| League or leader measure | 7b2b0ee4 | 88a531fe |
| --- | ---: | ---: |
| Pass attempts per club-game | 32.889 | 33.789 |
| Receiving targets per club-game | 31.880 | 32.941 |
| Field-goal attempts per club-game | 1.905 | 1.976 |
| Made field goals per club-game | 1.633 | 1.695 |
| Median leading kicker attempts | 45.0 | 47.0 |
| Median leading kicker makes | 40.0 | 41.5 |

| Kick distance | Attempts per club-game (7b2b0ee4) | Attempts per club-game (88a531fe) | Make rate (7b2b0ee4) | Make rate (88a531fe) |
| --- | ---: | ---: | ---: | ---: |
| Under 40 | 0.921 | 0.953 | 95.9% | 96.0% |
| 40–49 | 0.541 | 0.557 | 82.7% | 82.7% |
| 50–59 | 0.409 | 0.431 | 70.1% | 70.2% |
| 60 or longer | 0.034 | 0.035 | 47.4% | 48.0% |

| Season leader category | Mean paired change | From opportunity count | From production per opportunity |
| --- | ---: | ---: | ---: |
| passingYards | +560.88 | +108.75 | +452.12 |
| receptions | -5.31 | +0.42 | -5.74 |
| receivingYards | +167.78 | +61.67 | +106.11 |
| fieldGoals | +1.45 | +1.48 | -0.03 |
