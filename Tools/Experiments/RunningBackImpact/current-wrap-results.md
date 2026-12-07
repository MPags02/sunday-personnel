# Run-wrap strength trial

The control is `bf4a05a5`. The trial is `d87e6213`.

## Development

| Roster arm | Remaining raw SD | Remaining adjusted SD | YPC | Lowest quartile YPC | Points/team-game |
| --- | --- | --- | --- | --- | --- |
| opening | 0.708 → 0.660 | 0.761 → 0.713 | 3.929 → 3.914 | 2.990 → 3.024 | 18.991 → 19.162 |
| halfPower | 0.517 → 0.507 | 0.577 → 0.561 | 3.837 → 3.829 | 3.088 → 3.114 | 18.968 → 19.002 |
| halfPowerSpeedAwareness | 0.371 → 0.331 | 0.417 → 0.374 | 3.676 → 3.654 | 3.100 → 3.126 | 18.371 → 18.432 |

| Opening rosters | 3 YPC or less clubs | Charted held YAC | Charted escaped YAC | 20+ carries |
| --- | --- | --- | --- | --- |
| Control | 13 | 1.134 | 8.297 | 1065 |
| Trial | 9 | 1.121 | 8.240 | 1053 |

## Independent

| Roster arm | Remaining raw SD | Remaining adjusted SD | YPC | Lowest quartile YPC | Points/team-game |
| --- | --- | --- | --- | --- | --- |
| opening | 0.632 → 0.623 | 0.694 → 0.676 | 3.986 → 3.921 | 3.063 → 3.077 | 18.774 → 18.480 |
| halfPower | 0.487 → 0.513 | 0.531 → 0.557 | 3.893 → 3.887 | 3.174 → 3.141 | 18.310 → 18.475 |
| halfPowerSpeedAwareness | 0.274 → 0.265 | 0.310 → 0.294 | 3.782 → 3.807 | 3.269 → 3.329 | 17.725 → 17.534 |

| Opening rosters | 3 YPC or less clubs | Charted held YAC | Charted escaped YAC | 20+ carries |
| --- | --- | --- | --- | --- |
| Control | 10 | 1.145 | 8.253 | 1116 |
| Trial | 7 | 1.132 | 8.196 | 1064 |

The original NFL comparison measured a 0.289 raw and 0.340 situation-adjusted remaining club standard deviation.
The trial passed 24 focused tests and the unchanged control passed 23. Both cleared the pressure reference suites. The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47897666620) checked all 4,896 games per engine and 233,614 control handoffs versus 233,622 trial handoffs over the same six calendars and three roster arms.

The opening-roster trial improved the bottom quartile by 0.034 YPC in development and 0.014 in independent calendars. Independent league running-back YPC fell by 0.065 and scoring by 0.294 points per club-game. The independent raw spread shrank by 0.009 YPC and still exceeded twice the NFL comparison. Four of the six opening-roster seeds improved the raw spread, and the independent half-power arm spread widened. Keep this trial outside the release queue. The strength change reduces part of the spread, with most of the excess still present.

The scope covers travel through a held wrap in both current formulas. The contact decision, carry selection and escape equation stay at their released settings. Changes to game outcomes can alter later play calls and possessions within the same fixture.

## Where the spread remains

| Cohort and engine | Before charted contact | After charted contact | Without a charted contact | Total |
| --- | ---: | ---: | ---: | ---: |
| Development control | 0.093 | 0.270 | 0.138 | 0.501 |
| Development trial | 0.096 | 0.199 | 0.141 | 0.436 |
| Independent control | 0.072 | 0.236 | 0.091 | 0.399 |
| Independent trial | 0.085 | 0.203 | 0.101 | 0.389 |

Values are contributions to the sampling-corrected between-club variance in yards per carry. Each stage uses its covariance with total yards and the matching game-sampling correction. On independent calendars, the after-contact contribution fell by 0.033, while gains before or without a charted contact accounted for another 0.022 of variance. The stage comparison describes the simulated results. Later possessions and tackles can differ between engines.
