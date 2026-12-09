# Passer spread and carryover after the published rush release

Six matched nine-season careers cover 54 seasons and 14,688 regular-season games on each of `26b041c2` and `88a531fe`. The recorded film reconciles 966,541 and 968,258 official attempts respectively. The 200-attempt qualification retains 869,763 and 875,795 of those attempts. [Hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48317950154)

| Completion-rate measure | Earlier engine | Rush release | Change and paired-career 95% interval |
| --- | ---: | ---: | ---: |
| Raw seasonal spread | 5.556 pp | 5.831 pp | +0.276 pp, −0.021 to +0.702 |
| Spread adjusted for pressure, down and first read | 4.912 pp | 4.777 pp | −0.135 pp, −0.383 to +0.187 |
| Spread adjusted for pressure, down and actual target depth | 4.883 pp | 4.742 pp | −0.141 pp, −0.379 to +0.106 |
| Odd/even raw completion correlation | 0.681 | 0.712 | +0.031, −0.003 to +0.069 |
| Odd/even actual-target-adjusted correlation | 0.631 | 0.605 | −0.026, −0.073 to +0.019 |

The raw spread rose while the adjusted spread fell on the observed careers. Both intervals span zero. The estimated gap between the raw and actual-target-adjusted spread grew from 0.673 to 1.089 points. The comparison captures the combined effect of the releases between the two revisions.

| Adjacent-season ANY/A cohort | Earlier pairs | Earlier correlation | Rush-release pairs | Rush-release correlation |
| --- | ---: | ---: | ---: | ---: |
| All qualifiers | 1,152 | 0.498 | 1,178 | 0.516 |
| Stayed with one club | 949 | 0.574 | 965 | 0.567 |
| Changed single clubs | 140 | −0.007 | 145 | 0.216 |
| Multiple clubs in either season | 63 | 0.221 | 68 | 0.468 |

The same-club correlation stays near 0.57. The smaller mover groups are descriptive and sensitive to which players qualify for consecutive seasons. The results keep supporting-cast and continuity changes relevant to #389. The planned checkpoint remains the first published engine with the scheme, injury and starter updates in #325, #332 and #356.

All seven artifact ZIPs passed SHA-256 verification. Rerunning the reducer reproduced the hosted report byte for byte. An independent calculation matched the 54-season calendars, official attempts, raw spread and every carryover cohort and correlation. [Hosted report artifact](https://github.com/MPags02/sunday-personnel/actions/runs/48317950154/artifacts/16296416684)
