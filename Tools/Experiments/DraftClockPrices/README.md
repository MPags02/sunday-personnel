# Live draft price experiment

This observer replays a whole seven-round draft from an ordinary saved career. Its isolated draft call evaluator changes the value of waiting or paying an additional right. The inherited player selection, staff evaluations, player contracts, ownership transfers and camp transition come from commit 6733caf. The GM selects the first remaining tackle, edge rusher, receiver or corner by the public board and keeps all original picks. Each completed transaction names the actual prospect, opposing clubs, slots and supplemental right.

Compile `main.swift` against the optimized, testable PersonnelCore library and its matching Swift module from this branch. Invoke `DraftClockPrices SAVES_DIRECTORY CAREER_UUID ARM` on a saved career immediately before the draft. The observer loads the career from disk and works in memory. To make or reopen an ordinary save, use [the public Windows replay tool](https://github.com/MPags02/sunday-personnel/blob/f9377d17b7e3bb840b00d7a91ddc72a29852e01e/Tools/replay_draft_clock_offers.py).

| Arm | Club reservation | Completed moves in ten drafts |
|---|---|---:|
| base | Original scouting-width price | 84 |
| replacement | Value of extra pick against an undrafted alternative, measured in each club's own grades | 720 |
| paired | Same fallback, with additional value for keeping an uncertain selection | 124 |
| chart-base | Changed known-slot prices with the original scouting-width reservation | 122 |
| chart-udfaHalf | Value above the undrafted fallback with half of the target's scouting width | 154 |
| chart-udfaSE | Same fallback with the target's estimated standard error | 126 |
| chart-udfaPairedSE | Same fallback with uncertainty from both the named target and waiting alternative | 97 |

The inputs were the first normal classes in seeds 92741, 92867, 92743, 92761, 92783, 92801, 92821, 92843, 92881 and 92903. The old reservation put 46 of its 84 moves in round one and produced none in rounds six or seven. The measured slot shape with the paired estimates produced 20, 12, 16, 21, 17, 10 and 1 by round. The medians were 2, 5, 4, 9, 9, 24.5 and 29 slots. The four NFL cohorts had just five round-one examples and one round-seven example of this exact exchange.

The 720-move arm assigns very little value to owning another late pick when the preferred players look similar to unsigned prospects. The arm with half the width overuses future seventh-round rights. These trials are separate from the runtime. The generic feasibility and acceptance step in this observer still runs the original trade builder. A production port using a different builder must replay the outcomes.

[Official NFL transaction sample and original game](https://github.com/MPags02/sunday-personnel/issues/100) · [Independent known-slot pricing study](https://github.com/MPags02/sunday-personnel/issues/103)
