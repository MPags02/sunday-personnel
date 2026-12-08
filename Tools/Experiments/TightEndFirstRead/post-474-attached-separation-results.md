# Attached tight-end first reads after #474

The attached-route change reduced the elite tight end’s first-target advantage in both the original and held-out calendars. The pooled intervals for point margin and offense scoring include zero for both GM and rival teams.

The test compares release d4230fb2 with review 0d7bd86d. Both arms matched the same 32 seeds, starter identities and 2,176 games. The trial passed 57 targeted checks, including both unchanged pressure suites. [Hosted runs and artifacts](https://github.com/MPags02/sunday-personnel/actions/runs/47967406759).

| Teams | Change in elite first-target share advantage (points) | Change in elite scoring-margin advantage (points per game) |
| --- | ---: | ---: |
| Original GM calendars | -1.02 (-1.55 to -0.54) | -0.44 (-1.22 to +0.38) |
| Original rival calendars | -0.63 (-1.25 to -0.01) | +0.58 (-0.37 to +1.44) |
| Held-out GM calendars | -0.96 (-1.60 to -0.27) | -0.20 (-1.15 to +0.75) |
| Held-out rival calendars | -0.66 (-1.23 to -0.11) | -0.15 (-1.07 to +0.74) |
| All GM calendars | -0.99 (-1.40 to -0.56) | -0.32 (-0.93 to +0.31) |
| All rival calendars | -0.64 (-1.06 to -0.23) | +0.22 (-0.44 to +0.86) |

Each change compares the 92-versus-75 rating difference before and after the patch. The intervals resample paired calendar seeds. The first-target share denominator is targeted passes. The companion data also preserve catches, receiving yards, touchdowns, sacks and wins.

The Mac queue retains the existing attached-route row. The earlier b169c release can change pass anticipation and rush timing, so the next release check must use the predecessor that actually lands. The running-back and linebacker parts of #327 remain open.
