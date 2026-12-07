# Pro running-back escape trial

The [completed opening-roster replay](https://github.com/MPags02/sunday-personnel/actions/runs/47915980119) matched 1,632 games per engine on six fixed calendars and repeated one 272-game calendar byte for byte on each engine. The control's six opening-roster summaries reproduce the earlier trait experiment exactly. The [control](pro-escape-control.json) and [trial](pro-escape-trial.json) files reproduce the hosted report. The [26 control checks](https://github.com/MPags02/sunday-personnel/actions/jobs/146965861511) and [27 trial checks](https://github.com/MPags02/sunday-personnel/actions/jobs/146965860682) passed, including both existing pressure references.

The trial limits the running back's power contribution to wrap escapes around 70. The [review rebased on the published #474 engine](https://github.com/MPags02/sunday-personnel/commit/933714f458fe40255a0db9a61a43406463d6a401) has the exact tested tree. Raw rushing spread fell on all six schedules. In the independent calendars, the bottom quartile gained 0.141 YPC and league-wide YPC fell by 0.024. Held tackles still finish at nearly the same distance. Escaped yards and 20-yard gains fell in both cohorts.

The independent raw spread of 0.587 remains above the original study's NFL comparison of 0.289. These replays cover frozen opening rosters. Full careers will show how club spread, rushing volume, scoring and fumbles respond over time.

Control: 025639936ac6f16a4b1024d682cfd59890f812d5. Trial: 0e7e8c9afb3b62d12503cf79a4833ca16de3e905.

## Development

| Metric | Control | Trial | Paired change |
| --- | ---: | ---: | ---: |
| Raw spread | 0.715 | 0.620 | -0.095 |
| Situation-adjusted spread | 0.783 | 0.687 | -0.096 |
| League YPC | 3.951 | 3.912 | -0.039 |
| Bottom-quartile YPC | 2.968 | 3.053 | +0.084 |
| Points per club-game | 18.834 | 18.866 | +0.032 |
| After-contact variance | 0.266 | 0.163 | -0.103 |
| 20+ carries per 100 attempts | 2.775 | 2.711 | -0.064 |
| Fumbles per 100 attempts | 1.578 | 1.573 | -0.006 |
| Escapes per 100 charted contacts | 17.939 | 17.515 | -0.424 |
| Held YAC | 1.138 | 1.138 | +0.000 |
| Escaped YAC | 8.270 | 8.172 | -0.098 |

## Independent

| Metric | Control | Trial | Paired change |
| --- | ---: | ---: | ---: |
| Raw spread | 0.730 | 0.587 | -0.143 |
| Situation-adjusted spread | 0.795 | 0.644 | -0.151 |
| League YPC | 4.036 | 4.012 | -0.024 |
| Bottom-quartile YPC | 2.976 | 3.117 | +0.141 |
| Points per club-game | 18.809 | 18.724 | -0.085 |
| After-contact variance | 0.312 | 0.176 | -0.136 |
| 20+ carries per 100 attempts | 2.925 | 2.838 | -0.088 |
| Fumbles per 100 attempts | 1.485 | 1.557 | +0.072 |
| Escapes per 100 charted contacts | 18.275 | 18.092 | -0.183 |
| Held YAC | 1.142 | 1.148 | +0.006 |
| Escaped YAC | 8.395 | 8.189 | -0.206 |
