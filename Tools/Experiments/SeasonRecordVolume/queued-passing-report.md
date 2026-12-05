# Record volume after the queued passer and receiver reviews (#436)

The same four seeds played four seasons each, for 4,352 games per revision. The experiment starts from public `6f214b46`. The projections add the exact queued #402 kicking patch, then b146’s rival quarterback review (#356), then b150’s receiver rotation (#358). Each comparison changes one set of existing patches. [Kicking control](https://github.com/MPags02/sunday-personnel/actions/runs/47514543725) · [Quarterback and receiver comparisons](https://github.com/MPags02/sunday-personnel/actions/runs/47515701043)

| Median of the individual season leader | Released | + #402 | + #356 | + #358 | NFL 2021–25 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Passing yards | 5,041.5 | 5,105.5 | 5,154.5 | 5,004.5 | 4,918 |
| Passing-yard leader attempts | 640 | 626 | 647 | 615 | 648 |
| Passing-yard leader yards per attempt | 7.85 | 8.30 | 8.13 | 8.25 | 7.88 |
| Receptions | 130.5 | 128 | 133 | 136 | 129 |
| Reception leader targets | 191.5 | 185 | 193.5 | 187.5 | 181 |
| Receiving yards | 1,751 | 1,819 | 1,700 | 1,698.5 | 1,799 |

NFL values come from the [original season-volume study](https://github.com/MPags02/sunday-personnel/blob/dd0f9cafa6a86d3e0f6e9c1842f72a76f54853f6/Tools/Experiments/SeasonRecordVolume/README.md). League attempts are 34.75, 34.98, 35.07 and 34.75 per team-game across the four engine arms. The full projected stack lowers the median passing-yard leader's attempts to 615, and his higher efficiency keeps the median above the NFL sample. The median reception leader still sees about seven more targets and catches seven more balls than comparable modern NFL leaders.

Individual record crossings in the full projection were two for passing yards, three for receptions, four for receiving yards and two for field goals. Those three reception crossings occurred in two seasons. The control counted one, five, two and one. Rotations can lower typical lead-player volume on some baselines while leaving exceptional players in the tail. The same #358 patch lowered median receptions in the earlier study. Recheck on a longer sample after the queued dependencies land and split the passing leader's efficiency by completion depth, yards after catch and installed concepts. Keep #325's situational play mix with its existing owner.
