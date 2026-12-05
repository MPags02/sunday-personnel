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
