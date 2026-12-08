# Player skill movement in the released rushing game

After #420, the rated speed of backs carrying the ball fell **6.881 points** from season one to six. Differences within the recorded player-origin groups accounted for **6.695 points** and the changing shares of those groups for **0.185**. On-field linebacker awareness rose **6.262 points**, also almost entirely within origin groups. The difference in RB speed drift between the two releases was **−0.855 points**, with a 95% interval of **−2.612 to +0.839**. [Prior release](https://github.com/MPags02/sunday-personnel/actions/runs/47919113283) · [#420 replay](https://github.com/MPags02/sunday-personnel/actions/runs/47979909257)

Opening-day roster speed for backs fell 7.367 points. Same-player in-season changes contributed −3.056 and in-season turnover −1.453. Same-player changes through retention contributed +2.478, and later roster arrivals and departures contributed +3.986. The remaining −9.323 sits in offseason movement the existing ledger cannot assign individually. It includes retention entries and exits, and skill changes in camp or later in the offseason. The source restores temporary season skill changes before beginning its annual review. Pinning down that movement requires roster snapshots across the annual review and camp. [Published retention code](https://github.com/MPags02/sunday-personnel/blob/838e47a2286410b5e63a8bb54772e6a03ce23cd3/Sources/PersonnelCore/League/Offseason.swift#L109)

| On-field skill | Earlier drift | #420 drift | #420 share change | #420 within-origin change | Paired drift change [95% interval] |
| --- | ---: | ---: | ---: | ---: | ---: |
| carrier RB speed | -6.026 | -6.881 | -0.185 | -6.695 | -0.855 [-2.6124, +0.8391] |
| carrier RB power | -1.005 | -1.702 | -0.763 | -0.939 | -0.698 [-2.7336, +1.6040] |
| blocking OL power | -1.982 | -1.881 | -1.105 | -0.777 | +0.100 [-0.7876, +0.8890] |
| blocking OL technique | +2.795 | +2.820 | -0.902 | +3.722 | +0.025 [-0.9513, +0.9457] |
| run defense DT power | -0.637 | +0.368 | -0.827 | +1.195 | +1.006 [-0.6583, +2.4642] |
| run defense EDGE technique | +4.443 | +3.296 | -0.610 | +3.906 | -1.147 [-1.8496, -0.3392] |
| run defense LB awareness | +5.763 | +6.262 | -0.044 | +6.306 | +0.499 [-0.6012, +1.7997] |
| run defense LB technique | +3.832 | +4.561 | +0.577 | +3.983 | +0.729 [-0.8256, +2.4636] |

| #420 roster skill | Opening day drift | Same players in-season | In-season turnover | Same players at retention | Post-retention turnover | Other offseason movement |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| RB speed | -7.367 | -3.056 | -1.453 | +2.478 | +3.986 | -9.323 |
| RB power | -2.583 | -1.748 | -1.862 | +4.740 | +3.298 | -7.012 |
| OL power | -2.770 | -1.016 | -1.708 | +3.582 | +0.766 | -4.395 |
| OL technique | +2.354 | +1.017 | -2.473 | +2.894 | +1.080 | -0.164 |
| DT power | -0.110 | -1.093 | -2.810 | +5.537 | +3.430 | -5.173 |
| EDGE technique | +2.561 | +1.154 | +0.092 | +2.249 | +0.805 | -1.739 |
| LB awareness | +4.752 | +1.083 | -1.084 | +4.578 | +1.953 | -1.778 |
| LB technique | +3.092 | +1.097 | -0.979 | +1.162 | +3.446 | -1.633 |

Each release contributes eight seeds and 48 seasons, totaling 13,056 regular-season games. Offense and defense samples are taken from designed runs. The four player origins are opening roster, later draft, undrafted rookie pool and other arrival. Changes within an origin group include changes in the players selected and their current ratings. The roster calculation follows returning players at the same position at each checkpoint. Values are equal-weight means over the eight careers. The interval resamples the paired careers. Read the results as exposure and roster accounting, separate from the held first-wrap gameplay change. [Earlier same-snap study](https://github.com/MPags02/sunday-personnel/blob/815a6c8dadbf1ca30f2d7d3e2ab377ffa8e8dee2/Tools/Experiments/RushingCareerDrift/fixed-wrap-same-state-results.md)

Unpack the four directories identified in the [released rushing comparison](released-personnel-results.md). The reducer reconciles all cohort counts and skill sums and the five stage contributions for each seed and skill.

```sh
python3 -B Tools/Experiments/RushingCareerDrift/released-personnel-skill-drift.py /path/to/artifacts
```
