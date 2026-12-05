# Linebacker awareness and run fits

The released engine uses a linebacker's awareness in the race to the run landmark and again when spotting the first wrap. The 75-to-92 awareness-only upgrade reduced opponent gains by 0.45 yards per carry in the preceding b161 study. This replay asks how much of that effect depends on each of the two uses.

All four experiment arms replay the same 272 fixtures from 16 calendars with the same selected starter, opponent, venue and game seed. The rated profiles are the original 75 baseline, the awareness-only 92 and the elite 92. The two isolated arms hold only a linebacker's awareness at 75 for the named calculation. The combined arm holds it at 75 for both. The other skills, runner awareness, backfield handoff read and wrap finish rules stay on their released paths.

The workflow compiles temporary copies of the football files for each arm. The committed engine comes from `952af5516def777a6707d387c6f5fbfea2364d6b`. The earlier position study supplies the observer and seed selection. The report reconciles matched fixtures and includes a calendar-level bootstrap. No temporary game records are kept by the workflow.

## Results from the first four arms

| Engine arm | Awareness-only change in opponent YPC | Elite change in opponent YPC | Awareness-only first contacts added per 100 carries |
| --- | ---: | ---: | ---: |
| Released | -0.450 | -0.691 | 4.47 |
| Landmark reaction held at 75 | -0.446 | -0.653 | 0.35 |
| Both held at 75 | -0.378 | -0.579 | 0.27 |
| Contact-depth adjustment held at 75 | -0.434 | -0.709 | 3.85 |

Holding reaction awareness at 75 removed most of the increase in the selected player's first contacts, but the opposing team still lost 0.446 yards per carry. Holding both calculations at 75 left 0.378 of the released 0.450-yard decline. The carry effect needs a separate cause beyond those two calculations. The release comparison also reproduced the prior b161 results. [The four paired runs](https://github.com/MPags02/sunday-personnel/actions/runs/47480676491)

## Follow-up arms

The front's aggregate pursuit calculation uses the inside linebacker's awareness before the simulator assigns the fitter. It affects ordinary lanes, option blocking, short-yardage calls and two-point runs. The next pair holds that one input at 75, then holds it at 75 alongside the previous two calculations. The third arm holds the backfield handoff trigger at 75 and leaves the front's aggregate calculation and the two earlier inputs intact. All arms use the same fixture set and the same two upgrade profiles. These comparisons use temporary engine files.

## Aggregate pursuit and the existing box-duel patch

| Engine arm | Awareness-only change in opponent YPC | Elite change in opponent YPC | Awareness-only first contacts added per 100 carries |
| --- | ---: | ---: | ---: |
| Backfield handoff trigger held at 75 | -0.440 | -0.685 | 3.22 |
| Aggregate pursuit input held at 75 | -0.016 | -0.276 | 5.09 |
| Aggregate pursuit, contact depth and landmark reaction held at 75 | -0.040 | -0.285 | 0.77 |
| Queued b125 box duels | -0.014 | -0.391 | 4.26 |

Holding the inside linebacker's awareness at 75 in aggregate pursuit removed about 0.43 yards per carry of the released 0.45-yard awareness effect. First-contact gains persisted. The interval for the awareness-only yards-per-carry effect was −0.118 to +0.079. Holding only the backfield handoff trigger at 75 left the result close to the released engine. [Three additional controlled arms](https://github.com/MPags02/sunday-personnel/actions/runs/47481268845)

Claude's queued b125 patch already replaces the aggregate estimate for ordinary handoffs with playable box duels. On the projected tree the awareness-only effect dropped to −0.014 yards per carry (interval −0.126 to +0.093), and the upgraded linebacker still added 4.26 first contacts per 100 carries. The elite boost still reduced opposing carries by 0.391 yards each. [Projected b125 replay](https://github.com/MPags02/sunday-personnel/actions/runs/47481395164)

Check the effect after b125 lands. The remaining elite impact, tight-end target allocation and running-back carries are still open under #327.
