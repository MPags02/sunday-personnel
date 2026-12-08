# Single-season records after the head-coach release

Four matched 16-season careers cover 17,408 regular-season games on each engine.
The revisions span the head-coach release and other intervening changes. The comparison measures their combined effect.
Each comparison pairs the same calendar seed and career age. The leading player can change between versions.
A crossing counts one category in one season when at least one player exceeds the issue's threshold.

| Calendar | Engine | Passing yards | Receptions | Receiving yards | Field goals | All crossings |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 64511 | 26b041c2 | 0 | 2 | 1 | 1 | 4 |
| 64511 | cc15086c | 0 | 2 | 0 | 2 | 4 |
| 64512 | 26b041c2 | 0 | 1 | 1 | 5 | 7 |
| 64512 | cc15086c | 0 | 1 | 0 | 0 | 1 |
| 64513 | 26b041c2 | 0 | 1 | 0 | 5 | 6 |
| 64513 | cc15086c | 0 | 0 | 0 | 2 | 2 |
| 64514 | 26b041c2 | 0 | 2 | 0 | 0 | 2 |
| 64514 | cc15086c | 0 | 0 | 1 | 3 | 4 |
| All | 26b041c2 | 0 | 6 | 2 | 11 | 19 |
| All | cc15086c | 0 | 3 | 1 | 7 | 11 |

| League or leader measure | 26b041c2 | cc15086c |
| --- | ---: | ---: |
| Pass attempts per club-game | 33.573 | 32.889 |
| Receiving targets per club-game | 32.545 | 31.880 |
| Field-goal attempts per club-game | 1.962 | 1.905 |
| Made field goals per club-game | 1.679 | 1.633 |
| Median leading kicker attempts | 46.0 | 45.0 |
| Median leading kicker makes | 40.5 | 40.0 |

| Kick distance | Attempts per club-game (26b041c2) | Attempts per club-game (cc15086c) | Make rate (26b041c2) | Make rate (cc15086c) |
| --- | ---: | ---: | ---: | ---: |
| Under 40 | 0.939 | 0.921 | 95.9% | 95.9% |
| 40–49 | 0.554 | 0.541 | 82.6% | 82.7% |
| 50–59 | 0.433 | 0.409 | 70.3% | 70.1% |
| 60 or longer | 0.036 | 0.034 | 46.5% | 47.4% |

| Season leader category | Mean paired change | From opportunity count | From production per opportunity |
| --- | ---: | ---: | ---: |
| passingYards | -43.31 | -170.22 | +126.90 |
| receptions | -3.44 | -0.56 | -2.87 |
| receivingYards | +35.09 | +12.71 | +22.38 |
| fieldGoals | -0.58 | -0.44 | -0.14 |

## Findings and evidence

Crossings fell from 19 to 11 across the 64 matched seasons. Receptions fell from six to three, receiving yards from two to one, and field goals from 11 to seven. Passing yards stayed at zero. Field goals account for seven of the 11 current crossings.

League field-goal attempts fell from 1.962 to 1.905 per club-game, with the largest decrease from 50–59 yards. Conversion within each distance band moved by less than one percentage point. The leading kicker's 0.58 fewer makes on average decomposes into 0.44 from attempt volume and 0.14 from conversion. These are differences across the complete releases. The replay does not isolate a single coaching policy.

All four [pre-coach calendars](https://github.com/MPags02/sunday-personnel/actions/runs/48007468660) and all four [post-coach calendars](https://github.com/MPags02/sunday-personnel/actions/runs/48140099815) passed regular-season gamebook reconciliation. `compare-current.py` reproduced the hosted summary above byte for byte from the extracted `current-<seed>.jsonl` files in two separate directories.

| Release | Seed or report | Artifact ID | ZIP SHA-256 |
| --- | --- | ---: | --- |
| 26b041c2 | 64511 | 16143589973 | `c7f8df20cbca5b96c2fd457639eb518bc14f9a182d46fe88acfd2b6a50ddad23` |
| 26b041c2 | 64512 | 16143509787 | `70dc2d45e82b4a23760d190b13ca802400b0a662d1478a9ef57c126cf7657889` |
| 26b041c2 | 64513 | 16143249875 | `b84b49a2a7f2132aba3bd2de9ae30c914686a60ad9bd51c6ccb848f54bbca2cb` |
| 26b041c2 | 64514 | 16145377436 | `d60a691a6967056bd85cc55315a475827aac2f9378836a46a61520b88c259f8a` |
| cc15086c | 64511 | 16208641367 | `2ae71bf5f7236f0a1a1abf90ce1d05acc0f7e132cf671fa09ae9cdb8c4c1e1b9` |
| cc15086c | 64512 | 16206092634 | `7b42cd3806ebb8bba60d301ad87094b07352acaaf9fe5e6a8eaeb17db89407eb` |
| cc15086c | 64513 | 16208046784 | `1a3a1ba7a0d30d6225f441b197a6d087191565371145317d906e3b45a990d991` |
| cc15086c | 64514 | 16206057222 | `5ca8c6f8f73a96584eb952b9dfa4a26e5687c616ac07f3ff2d5038d0f8a1ff80` |
| cc15086c | Hosted summary | 16207272423 | `44fe61b06a35b8469804ac1017dd713cead7c6cd3c3feb0172cc606a0f406355` |
