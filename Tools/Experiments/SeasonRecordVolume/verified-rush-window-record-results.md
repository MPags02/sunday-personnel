# The rush and throw-window step increased season records

The comparison follows four matched 16-season careers through the route-depth revision, the rush and throw-window revision, and the final protection and clock release. Each revision covers 17,408 regular-season games. A crossing means at least one player in a season exceeded the issue's threshold.

| #436 category | After route depth | After rush and throw-window changes | After protection and clock changes |
| --- | ---: | ---: | ---: |
| Passing yards | 0 | 11 | 5 |
| Receptions | 5 | 5 | 3 |
| Receiving yards | 1 | 11 | 9 |
| Made field goals | 11 | 14 | 14 |
| All crossings | 17 | 41 | 31 |
| Crossings after career season four | 16 | 40 | 25 |

The middle revision, `a5e053a0`, added 24 crossings. The later protection and two-minute step removed ten. The middle revision changes rush timing, route choice and underneath depth distribution, and the pressure count that prompts a quick answer. The comparisons establish their combined effect on the matched careers. [Rush and throw-window revision](https://github.com/MPags02/sunday-personnel/commit/a5e053a0ffbffc1355290c6f9fb21e929f53288e) · [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/48315075879)

## What drove the leader gains

At the rush and throw-window step, throws of 10 or more air yards rose from 17.3% to 32.7% of league attempts. Their share rose from 22.1% to 40.3% of attempts by season passing-yard leaders, and from 30.9% to 51.6% of targets for season receiving-yard leaders.

| Mean leader yardage contribution | Passing | Receiving |
| --- | ---: | ---: |
| More attempts or targets | +30.98 | +160.08 |
| Different mix of target depths | +489.81 | +137.37 |
| Completion rates within depth groups | +78.86 | −73.06 |
| Yards per catch within depth groups | +17.51 | +13.46 |
| Total | +617.17 | +237.84 |

Deeper targets accounted for about 84% of the passing leader's gain per attempt, and more targets accounted for about two-thirds of the receiving leader's gain. The later protection and clock step took back 93.64 yards from the passing leader and 68.12 from the receiving leader. Kicking leaders made 0.80 more field goals in the middle step, with 0.96 from added attempts and −0.17 from conversion. The remaining +0.34 in the final step comprised +0.22 from attempts and +0.12 from conversion, with rounding in the displayed figures.

The depth partition pairs calendar and career age. Each season can have a different leader. It weights the opportunity, mix and outcome terms symmetrically across the two profiles. A depth bucket without attempts in one profile uses the other profile's rate to assign its change to mix. A bucket without catches in one profile uses the other profile's yards per catch where available. The resulting terms reconcile to the observed yardage change for each season. The alternative partition by called concept gives the same total efficiency change. Both partitions describe the film recorded under the full revision.

The next mechanical check can vary the underneath depth distribution while carrying the published pressure clocks, quick answers and support assignments. A viable change still needs to reconcile the player lines, preserve the unchanged pressure references and allow outlier seasons.

## Verification

All 13 ZIPs passed SHA-256 checks, both hosted reports reproduced byte for byte, and a separate count reproduced each threshold crossing from the officials' leading totals. The reducer checks that each group's opportunities, completions and yards sum to the recorded profile before decomposing the differences. [Hosted report job](https://github.com/MPags02/sunday-personnel/actions/runs/48315075879/job/148355323149) · [Earlier route depth comparison](https://github.com/MPags02/sunday-personnel/blob/48ec55e7fbd547b22940174366ceefc51f1e1d23/Tools/Experiments/SeasonRecordVolume/verified-route-depth-and-rush-clock.md)
