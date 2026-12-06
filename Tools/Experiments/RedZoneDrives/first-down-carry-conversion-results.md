# Why first-down runs score more often from the 6–10 (#386)

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47656689644) repeats the same 6,528 simulated games and 1,087 NFL regular-season games. The older results match exactly after excluding the detailed fields. Each source uses its previous definition of a designed carry and records the official yardage. All first-down carries in both sources had recorded yardage. [Earlier opportunity comparison](https://github.com/MPags02/sunday-personnel/blob/0dc0679000e619313bc8f179236d63797347b9d4/Tools/Experiments/RedZoneDrives/matched-carry-opportunities.md)

| Distance to goal | NFL touchdowns / carries | Simulated touchdowns / carries |
| --- | ---: | ---: |
| 6 | 34/225 (15.11%) | 271/1,265 (21.42%) |
| 7 | 38/235 (16.17%) | 223/1,337 (16.68%) |
| 8 | 18/212 (8.49%) | 178/1,252 (14.22%) |
| 9 | 15/245 (6.12%) | 188/1,290 (14.57%) |
| 10 | 14/171 (8.19%) | 120/1,038 (11.56%) |
| All first-down designed carries | 119/1,088 (10.94%) | 980/6,182 (15.85%) |

There are eight exact starting-yard and yards-to-go groups with designed carries in both sources, covering all 1,088 NFL carries and 6,159 simulated carries. Weighting both sources by the simulated mix gives 11.01% versus 15.86%. Weighting both by the NFL mix gives 10.94% versus 15.92%. The carry selection and situation comparisons therefore leave a roughly five-point difference in conversion.

| Result per designed carry | NFL | Simulation |
| --- | ---: | ---: |
| Zero yards or a loss | 19.12% | 19.27% |
| One to three yards | 41.45% | 37.92% |
| Four yards through one short of the goal | 28.49% | 26.97% |
| Goal line reached | 10.94% | 15.85% |

The simulation has about as many zero-or-negative gains and more goal-line finishes, particularly from the 6, 8 and 9. Ordinary handoffs account for 810 of 980 simulated touchdowns and score on 14.56% of 5,562 carries. Designed quarterback keeps make up 310 carries and 132 touchdowns. Escaped charted first contacts account for 546 touchdowns in 767 carries, first contacts that held account for 49 in 4,808, and 385 touchdowns have no charted first contact. The NFL data used here supplies no comparable first-contact chart. These categories identify where to look in the simulator and cannot attribute the measured difference to NFL tackle rates.

Retain the queued passing breakup. The next comparison can separate lane availability, the charted first contact, and the run's continuation once that contact is escaped. Keep the general run-contact and blocking work in its existing lane. [Issue #386](https://github.com/MPags02/sunday-personnel/issues/386)
