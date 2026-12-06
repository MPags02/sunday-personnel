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

## Refit and shell landmark follow-up

The [updated role trace](https://github.com/MPags02/sunday-personnel/actions/runs/47524512091) replayed 1,088 matched games per engine. It uses the real first-contact wrap, including the clean-wrap adjustment, and records eligible held routes even when the helper solver found no candidate. A credited, non-scoring deep completion without a fumble qualifies for the gamebook comparison.

| Engine | Held tackles with no route safety | Box safety down | Actual assists | At least one safety classified free | A free safety could reach | Any generic safety landmark could reach |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Refit and contact | 286 | 23 | 0 | 27 | 1 | 25 |
| Refit, contact and #427 | 294 | 32 | 0 | 33 | 0 | 27 |

On the #427 projection, 16 of the 27 apparent arrivals from the generic landmarks were the target’s own bracket safety. Another eight were a different receiver’s bracket safety, two were the target marker, and one was the first route’s marker. All 32 box-safety-down catches lacked a free safety in the observed chase list. The coverage label and the box safety’s actual assignment describe different parts of the call.

Gamebook help on the refit and contact projection was 8.84% at 20–29 air yards and 7.87% at 30+. With #427 it was 9.93% and 9.04% respectively. Both bands remain above the earlier NFL comparison. A generic fallback would credit defenders from starting positions that do not match their assignments.

[Review `063ca825`](https://github.com/MPags02/sunday-personnel/commit/063ca825b0e718b4735d1106184190358ec97ec8) tests the target’s bracket safety on the #427 projection. The safety can join a deep wrap from the catch position calculated by the existing bracket pursuit model. The original first tackler retains primary credit, and a safety already pursuing as the original marker enters only once. The [paired check](https://github.com/MPags02/sunday-personnel/actions/runs/47525469397) reuses the same four game schedules and runs the bracket and unchanged pressure cases. Off-route defenders still need independently modeled paths before their assistance can be evaluated.

## Pursuit from the target’s bracket

A [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47525469397) ran 1,088 games per arm on the pressure refit, the contact changes and the #427 shell adjustment. The [candidate](https://github.com/MPags02/sunday-personnel/commit/063ca825b0e718b4735d1106184190358ec97ec8) lets the safety assigned to the target’s bracket pursue after the catch from its existing bracket position. A normal route safety keeps precedence. The candidate adds no generic pursuit fallback.

| Measure | Control | Candidate |
| --- | ---: | ---: |
| Held catches without a normal route safety | 294 | 294 |
| Safety assists on those catches | 0 | 3 |
| Safety assists among the 494 held catches with a normal route safety | 127 | 127 |
| Gamebook assist rate on tackled 20–29-yard completions | 80 / 806 (9.93%) | 83 / 806 (10.30%) |
| Gamebook assist rate on tackled 30+-yard completions | 32 / 354 (9.04%) | 32 / 354 (9.04%) |

The bracket-position tests and existing pressure-reference tests passed. The three new assists were on 20–29-yard completions. The candidate leaves safeties on other routes in their existing roles. It has no observed effect at 30+ yards, and the gamebook assist rates remain above the NFL comparison of 6.97% and 4.97% in the two respective depth bands. Hold the candidate for a decision on the desired deep-assist rate after #394 and #427 land.

## Published retention and coverage engine

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47628822041) ran four fixed schedules and 1,088 games per arm on published `ae6e0ab15` and [bracket review `5c5588df`](https://github.com/MPags02/sunday-personnel/commit/5c5588dfd4601cbb110f23252ec7ddb7d1209e3c). Both include the released #394 wraps and #439 underneath coverage. For every seed, the arms produced identical counts of held catches by depth, shell and safety assignment, and identical numbers of gamebook tackles by depth.

| Measure | Published | With bracket pursuit |
| --- | ---: | ---: |
| Held catches at 20–29 yards without a route safety | 204 | 204 |
| Target-bracket assists on those catches | 0 | 5 |
| Held catches at 30+ yards without a route safety | 66 | 66 |
| Assists on those 30+ catches | 0 | 0 |
| Assists on held catches with a route safety | 123 | 123 |
| Gamebook assist rate on tackles at 20–29 air yards | 72 / 827 (8.71%) | 75 / 827 (9.07%) |
| Gamebook assist rate on tackles at 30+ air yards | 34 / 301 (11.30%) | 34 / 301 (11.30%) |

The five held-solver bracket credits yielded three additional recorded assists. The published rates are already above the earlier NFL comparison for both depth bands. Keep this candidate on review while #427 remains open, then measure the combined deep-tackle rates on the released shell changes. The bracket and unchanged pressure checks run separately in the linked workflow.
