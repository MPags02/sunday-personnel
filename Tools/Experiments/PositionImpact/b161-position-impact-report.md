# Position impact after the play-call release

[The b161 replay](https://github.com/MPags02/sunday-personnel/actions/runs/47477885734) passed both deterministic smoke runs and completed the same 16 calendars, with 272 paired fixtures per position.

| Effect of the 75-to-92 upgrade | b95 | Released b161 |
| --- | ---: | ---: |
| Running back target share, percentage points | +6.33 | +6.82 |
| Running back first-target share, percentage points | +5.43 | +6.09 |
| Running back receiving yards per target | +2.41 | +1.88 |
| Running back yards per carry | +0.71 | +0.69 |
| Tight end target share, percentage points | +5.19 | +5.60 |
| Tight end first-target share, percentage points | +4.06 | +4.55 |
| Opposing rushing YPC against the upgraded linebacker | −0.68 | −0.69 |
| Opposing rushing YPC against the awareness-only linebacker | −0.40 | −0.45 |

These deltas measure the ratings upgrade on each engine. The b161 comparison includes its published play-call, kickoff and pressure changes. First targets remain the largest contributor to the additional running back and tight end targets.

On b161, raising only the back's hands increased his target share 2.75 points and moved yards per target by −0.18 in this sample. The first read was being called partly on catch skill before the quarterback checked whether the route opened. [The backfield review](https://github.com/MPags02/sunday-personnel/commit/c63e354b0e8b0760c367667231b1a9df9ab06f4e) uses estimated short windows against each lineup's scouted coverage. Catch skill still applies during the catch. The [matched candidate replay](https://github.com/MPags02/sunday-personnel/actions/runs/47478747446) measures whether the change reduces extra targets and retains the value of genuine matchups.
