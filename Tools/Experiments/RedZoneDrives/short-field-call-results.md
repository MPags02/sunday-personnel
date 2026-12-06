# How the short-field play call becomes a run (#386)

The [same-draw trace](https://github.com/MPags02/sunday-personnel/actions/runs/47651688540) reran the six four-season careers on the queued end-zone-breakup projection. All 24 seed and season records match the earlier [carry comparison](https://github.com/MPags02/sunday-personnel/blob/0dc0679000e619313bc8f179236d63797347b9d4/Tools/Experiments/RedZoneDrives/matched-carry-opportunities.md) exactly after dropping the new trace fields. Every eligible second-, third- and fourth-down snap from the 2–5 had a trace. One existing play-call draw and the same empty-set outcome are used at each stage. Kneels, spikes, kicks and nullified plays are excluded, while scrambles count as dropbacks.

| Down, 2–5 from goal | Eligible sim snaps | Default pass | After short-yardage setup | After personnel | Actual dropback | NFL dropback |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Second | 7,303 | 44.30% | 44.30% | 40.79% | 40.79% | 51.26% |
| Third | 5,100 | 70.31% | 68.98% | 62.63% | 62.63% | 75.96% |
| Fourth | 909 | 66.34% | 66.56% | 61.50% | 61.50% | 75.00% |

The personnel step lowered the pass share by 3.51 percentage points on second down and 6.35 on third down. No traced snap had a check to a run, and the personnel-stage pass totals matched observed dropbacks. On goal-to-go snaps, 11 personnel raised the share from 44.34% to 46.57% on second down and 72.49% to 73.99% on third. Jumbo lowered it from 45.34% to 29.63% and 74.76% to 45.24%. On third-and-goal the short-yardage setup was present on 1,330 of 4,064 snaps and shifted the overall pass share by 0.82 percentage points.

A focused trial should start with the personnel pass adjustment on second- and third-and-goal from the 2–5. Recheck ordinary clock and late-clock situations separately, and preserve the field-goal and fourth-down choices. The trace estimates immediate call differences on the original snaps. A matched season replay is needed to measure touchdown and scoring changes once the decisions can change future game states. [Issue #386](https://github.com/MPags02/sunday-personnel/issues/386)
