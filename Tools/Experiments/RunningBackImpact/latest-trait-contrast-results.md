# Running-back trait replay

The [completed replay](https://github.com/MPags02/sunday-personnel/actions/runs/47912423998) compared released engine 549f3b67 and 02563993, whose tree matched the active #474 Mac candidate d4230fb2. It ran 13,056 paired game simulations per engine over six frozen opening-roster calendars and eight rating combinations. One 272-game opening-roster calendar repeated on each engine with identical carry and score output. The two [replay summaries](https://github.com/MPags02/sunday-personnel/actions/runs/47912423998#artifacts) regenerate the committed [trait contrasts](trait-contrasts.json) byte for byte. Season progression is outside this replay.

The observer moved each selected running-back trait halfway toward its league mean within each seed. A contrast is the average of four matched on/off comparisons per seed, spanning all settings of the other two traits. Each cohort uses three seeds. Raw spread is the mean across seeds of the sampling-corrected standard deviation in club running-back yards per carry. The bottom quartile is recalculated from the eight lowest-YPC clubs in each replay. Changes are in yards per carry, except points per club-game.

| Engine and cohort | Arm or contrast | Raw spread | League YPC | Bottom-quartile YPC | Points |
| --- | --- | ---: | ---: | ---: | ---: |
| Released, development | Opening rosters | 0.704 | 3.942 | 2.992 | 19.073 |
| | Power | −0.189 | −0.114 | +0.091 | −0.062 |
| | Speed | −0.157 | −0.115 | +0.034 | −0.442 |
| | Awareness | −0.014 | −0.030 | +0.005 | −0.189 |
| Released, independent | Opening rosters | 0.642 | 4.010 | 3.080 | 18.831 |
| | Power | −0.194 | −0.101 | +0.135 | −0.294 |
| | Speed | −0.101 | −0.083 | +0.043 | −0.427 |
| | Awareness | −0.060 | −0.026 | +0.025 | −0.162 |
| #474 projection, development | Opening rosters | 0.715 | 3.951 | 2.968 | 18.834 |
| | Power | −0.125 | −0.119 | +0.023 | +0.011 |
| | Speed | −0.114 | −0.137 | −0.010 | −0.291 |
| | Awareness | −0.029 | −0.034 | +0.005 | −0.071 |
| #474 projection, independent | Opening rosters | 0.730 | 4.036 | 2.976 | 18.809 |
| | Power | −0.187 | −0.103 | +0.130 | −0.293 |
| | Speed | −0.144 | −0.110 | +0.051 | −0.295 |
| | Awareness | −0.068 | −0.047 | +0.057 | −0.162 |

Power produced the largest average reduction in raw and adjusted spread in all four engine and cohort combinations. On the independent calendars, the after-contact contribution to club variance fell by 0.170 on the released engine and 0.174 on the #474 projection, in squared yards per carry. The speed contrasts reduced the contribution from runs without a charted contact by 0.038 and 0.071. These are covariance contributions to the variance of total rushing output. Plays and possessions can diverge when a trait changes.

The independent power-only arm moved raw spread from 0.642 to 0.492 on the released engine and from 0.730 to 0.544 on the projection. It lifted the bottom quartile in both and lowered league YPC and scoring. Compressing all three traits moved the spread to 0.276 and 0.315, respectively, with league YPC of 3.783 and 3.777. The original [NFL study](https://github.com/MPags02/sunday-personnel/blob/b33c2731/Tools/Experiments/RunningBackImpact/README.md) measured raw spread of 0.289.

Keep the rating-compression arms outside the release queue. The next controlled trial should vary the power differential after contact and track held-wrap gains, escapes, league YPC, scoring, and the bottom quartile on the same independent calendars. The earlier [held-wrap strength trial](current-wrap-results.md) moved the independent spread by 0.009 YPC and gives a comparison for a narrower change.
