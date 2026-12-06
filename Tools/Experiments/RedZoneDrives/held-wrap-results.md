# How held runners reach the end zone (#386)

The [control](https://github.com/MPags02/sunday-personnel/actions/runs/47661899747/job/146121092657) and [existing contact candidate](https://github.com/MPags02/sunday-personnel/actions/runs/47662825466) each replay 24 complete seasons and 6,528 scheduled games. Every original season field matches the corresponding result in the [earlier comparison](run-contact-comparison-results.md). The extra trace runs during the scheduled match and records first- and last-contact defenders, contact and end-zone spots, and the two wrap calculations. Both [unchanged pressure suites](https://github.com/MPags02/sunday-personnel/actions/runs/47658697901/job/146111020620) passed on the underlying product candidate.

The table covers first-down designed runs that start at the opponent's 6–10, have a charted first contact, and have no recorded first-contact escape. Distance is measured at first contact. Some older contact events lack a spot, so they have their own row.

| Yards remaining at first contact | Control TDs / carries | Existing contact candidate TDs / carries |
| --- | ---: | ---: |
| 0 | 1 / 1 | 0 / 0 |
| 1 | 8 / 27 | 4 / 5 |
| 2 | 18 / 100 | 15 / 33 |
| 3 | 11 / 204 | 40 / 142 |
| 4–5 | 11 / 852 | 104 / 895 |
| 6+ | 0 / 2,338 | 52 / 2,364 |
| Spot missing | 0 / 1,286 | 0 / 1,242 |
| **Total** | **49 / 4,808 (1.02%)** | **215 / 4,681 (4.59%)** |

The paired difference is +3.57 percentage points [95% interval +3.27, +3.96] across whole-career bootstrap draws. The result persists at a shared first-contact distance mix. At distances 2 through 11, each of which had at least ten carries in both arms, the control's distance weights produce 1.16% versus 7.21%. The candidate's weights produce 0.72% versus 6.15%.

| Distance on the candidate snap | Matched finishing traces | Actual touchdowns | Earlier wrap at same contact spot crosses goal | Revised wrap crosses goal | Earlier depth and wrap cross goal |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 1 | 0 | 1 | 0 | 1 |
| 2 | 29 | 11 | 13 | 11 | 12 |
| 3 | 139 | 39 | 50 | 39 | 2 |
| 4–5 | 878 | 102 | 43 | 102 | 0 |
| 6+ | 2,299 | 52 | 0 | 52 | 0 |
| **Total** | **3,346** | **204** | **107** | **204** | **15** |

At the same contact spot, the revised calculation creates 113 crossings and removes 16. All 113 added crossings occurred with at least four yards remaining. The traced candidate uses the original first wrap for all rows shown. Across the scheduled trace, 54 fumble outcomes and 39 traces without a matching final run are excluded from the same-snap comparison. Those counts apply before restricting to the matchup table. Earlier depth and wrap is a separate calculation on the frozen candidate snap. It does not re-run play selection, later contacts, possession changes, or any resulting game state.

The extended finish while wrapped is sufficient to explain the extra crossings in the matched snaps. The original replay separately found 56.82% red-zone drive conversion in the candidate, close to the 57.0% NFL reference, even as the first-down touchdown gap from the 6–10 widened. This evidence belongs with [#386](https://github.com/MPags02/sunday-personnel/issues/386) and the [existing #380 contact work](https://github.com/MPags02/sunday-personnel/issues/380). The separate passing breakup remains in the release queue. No additional balance change is proposed by this trace.

[held-wrap-results.py](held-wrap-results.py) reads the traced control, traced candidate, earlier control and earlier candidate JSONL files in that order and checks original-field equality before computing the tables.
