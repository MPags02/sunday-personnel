# First-wrap effects on identical handoffs

Across 172,769 paired handoffs, the first-wrap rule changed zero run lanes, first-contact defenders or contact depths. The ending game random state also matched on every pair. Both control cohorts reproduced their original 24-season reports byte for byte. This isolates the immediate wrap effect from changes in rosters, play calls and game situations as careers diverge. [Matched hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47975275133)

Backs under 65 power gained 0.094 yards per handoff in season one and 0.085 in season six. Backs at 80 or higher lost 0.145 and 0.135 yards respectively. The direct effect on lower-power runners persisted into season six. The whole-career trial still stays held because the team-level improvement for the lowest-YPC clubs faded and long gains fell. A lower-power back and a low-YPC club are different units. The whole-career comparison also includes changes in rosters, calls and game situations. [Earlier eight-career comparison](first-wrap-career-results.md)

The observer uses the released game’s pre-resolution state and samples regular-season running-back handoffs between the 11- and 89-yard marks with the short-yardage front excluded. Yards are measured before final play settlement, with field limits applied. Yards-per-handoff effects weight the eight careers equally and the brackets resample those careers. Escape and long-gain counts use all eligible handoffs. Only the original play advances the career.

| Career season | Runner power | Handoffs | Change in yards per handoff [95% interval] | Gained escapes | Lost escapes | Change in 20+ gains per 100 handoffs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | under 65 | 28,208 | +0.094 [+0.079, +0.111] | 414 | 0 | +0.025 |
| 1 | 65 to under 80 | 36,275 | -0.026 [-0.033, -0.019] | 34 | 135 | -0.022 |
| 1 | 80 and higher | 22,114 | -0.145 [-0.167, -0.120] | 0 | 375 | -0.118 |
| 1 | All | 86,597 | -0.017 [-0.023, -0.012] | 448 | 510 | -0.031 |
| 6 | under 65 | 29,451 | +0.085 [+0.075, +0.095] | 388 | 0 | +0.024 |
| 6 | 65 to under 80 | 36,081 | -0.017 [-0.022, -0.010] | 37 | 104 | -0.014 |
| 6 | 80 and higher | 20,640 | -0.135 [-0.152, -0.117] | 0 | 365 | -0.092 |
| 6 | All | 86,172 | -0.011 [-0.027, +0.003] | 425 | 469 | -0.020 |

| In-play differences | Count |
| --- | ---: |
| Run lane | 0 |
| First-contact defender or presence | 0 |
| First-contact depth or availability | 0 |
| Ending game RNG state | 0 |

Total handoffs across both ages and all eight careers = 172,769.

Download `fixed-wrap-first-four` and `fixed-wrap-second-four` from the hosted run and place the two JSONL files in the same folder to reproduce the tables.

```sh
python3 -B Tools/Experiments/RushingCareerDrift/summarize-fixed-wrap.py /path/to/artifacts
```
