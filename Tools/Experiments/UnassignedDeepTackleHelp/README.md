# Deep tackle help without a route safety

The fallback suggested in #418 found zero unassigned safeties across 751 held catches without an assigned route safety. Players present in `OpenFieldChase` on these snaps were the primary tackler, the first route's marker, or the safety bracketing a different receiver. A defender carrying another receiver could still break toward the ball after release. His path has to start from that coverage assignment.

| Replay | Held catches without route safety | Box safety down | Any chase safety | Unassigned chase safety | Would reach from the generic chase landmark |
| --- | ---: | ---: | ---: | ---: | ---: |
| Released `a207d8e5` | 368 | 42 | 281 | 0 | 19 |
| Claude projection `ab79d948` | 383 | 38 | 303 | 0 | 15 |

The generic chase landmark would have supplied 19 assists on the released engine and 15 on the projection. Those cases reused the starting spot of an unassigned safety for defenders already marking or bracketing other receivers. The replay checks reach against the current held-tackle trajectory. It pairs the same four roster and game-seed sets, records only scheduled snaps, and matches observations by play ID to credited gamebook completions. Claude's projection starts from an earlier main. These rates describe the two exact revisions and cannot isolate the effect of #392 and #394. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47494841696)

| Replay | Assisted tackles at 20–29 air yards | Assisted tackles at 30+ air yards |
| --- | ---: | ---: |
| Released `a207d8e5` | 13.20% (144/1091) | 11.79% (48/407) |
| Claude projection `ab79d948` | 16.32% (158/968) | 12.66% (48/379) |
| NFL, 2022–25 | 6.97% (105/1506) | 4.97% (29/583) |

The NFL comparison covers 2022–25 regular-season completions with a credited defensive tackle, excluding touchdowns and tries. A defensive assisted-tackle player ID or tackle-with-assist player ID counts as help. Both engine revisions already produce more deep help than this reference despite the group with no route safety. Any future change to post-release pursuit by assigned defenders should be checked together with #354, #392 and #394. [nflverse play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp)
