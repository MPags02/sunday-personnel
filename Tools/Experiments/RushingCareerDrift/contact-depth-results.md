# Where handoff yards fall across six seasons

On released d4230fb2, designed handoffs fell from 3.961 yards per carry in season one to 3.667 in season six. Yards after recorded contact account for about 0.148 of that decline. Carries without a first-contact record account for another 0.116. Those carries were both less frequent and shorter when they occurred. Yardage before recorded first contact fell by 0.028 yards per handoff.

By season six, the first-wrap trial lost 0.034 yards per handoff before recorded contact against the released engine. The arithmetic attributes nearly all of that difference to the depth of the contact. The uncertainty interval for the depth component reaches zero. The trial also lost 0.021 yards per handoff on carries without a first-contact record, largely because there were fewer of them. The full escape trial shows the same direction for those two yardage contributions. Both trials stay held under the existing late-career and long-run results. These comparisons describe the gamebooks after the careers diverged. A replay with the same rosters, calls and run context would isolate the wrap rule’s effect on first-contact depth. [Original full-escape replay](https://github.com/MPags02/sunday-personnel/actions/runs/47919113283) · [First-wrap replay](https://github.com/MPags02/sunday-personnel/actions/runs/47951413637)

The split covers 48 seasons and 13,056 regular-season games per engine. It uses the two recorded rushing types for handoffs. That is a wider population than the running-back-only comparison, which also requires a handoff concept and excludes scrimmage tries. A missing contact record describes what the gamebook contains. The rows for yards partition the observed output. Contact rates use all handoffs except the rate at or behind the line, which uses handoffs with recorded depth. Entries in brackets are 95% intervals from resampling the same eight matched careers. The second table allocates the change in yards per handoff using the average frequency and the average conditional yardage of the two arms.

| Metric | Main, season 1 | Main, season 6 | First-wrap trial vs main, season 6 | Full escape trial vs main, season 6 |
| --- | ---: | ---: | ---: | ---: |
| Yards per handoff | 3.961 | 3.667 | -0.081 [-0.1994, +0.0325] | -0.059 [-0.2131, +0.0898] |
| Before first contact | 0.958 | 0.929 | -0.034 [-0.0651, -0.0002] | -0.016 [-0.0413, +0.0125] |
| After held contact | 0.832 | 0.779 | -0.014 [-0.0418, +0.0115] | +0.002 [-0.0265, +0.0281] |
| After escaped contact | 1.315 | 1.221 | -0.010 [-0.0713, +0.0389] | -0.013 [-0.0876, +0.0550] |
| No first-contact record | 0.877 | 0.761 | -0.021 [-0.0561, +0.0138] | -0.032 [-0.0666, +0.0040] |
| Contact with distance missing | -0.021 | -0.023 | -0.002 [-0.0048, +0.0007] | +0.000 [-0.0035, +0.0044] |
| Contact depth recorded (%) | 89.392 | 90.038 | +0.012 [-0.3088, +0.3232] | +0.318 [+0.1313, +0.5180] |
| First-contact depth (yards) | 1.071 | 1.032 | -0.037 [-0.0726, +0.0009] | -0.021 [-0.0509, +0.0120] |
| Contact at or behind line (%) | 36.605 | 37.183 | +0.616 [-0.1402, +1.3235] | +0.263 [-0.3263, +0.9088] |
| No first-contact record (%) | 5.940 | 5.477 | -0.163 [-0.3452, -0.0029] | -0.178 [-0.3546, -0.0031] |
| Yards per handoff without first-contact record | 14.770 | 13.873 | +0.019 [-0.3756, +0.5321] | -0.139 [-0.5386, +0.2110] |

| Comparison | Recorded depth frequency | Average recorded depth | No recorded contact frequency | Average yards without recorded contact |
| --- | ---: | ---: | ---: | ---: |
| Main, season 6 minus season 1 | +0.007 [+0.0040, +0.0096] | -0.035 [-0.0635, +0.0016] | -0.066 [-0.0997, -0.0313] | -0.050 [-0.0830, -0.0161] |
| First-wrap trial vs main, season 6 | +0.000 [-0.0032, +0.0032] | -0.034 [-0.0653, +0.0007] | -0.022 [-0.0472, -0.0004] | +0.001 [-0.0198, +0.0292] |
| Full escape trial vs main, season 6 | +0.003 [+0.0013, +0.0054] | -0.019 [-0.0460, +0.0108] | -0.024 [-0.0476, -0.0005] | -0.008 [-0.0305, +0.0113] |

Main has 622,741 tabulated handoffs across 48 seasons, with an average of 1.99% above the running-back-only counts per season.
First-wrap trial has 623,071 tabulated handoffs across 48 seasons, with an average of 1.98% above the running-back-only counts per season.
Full escape trial has 624,010 tabulated handoffs across 48 seasons, with an average of 2.12% above the running-back-only counts per season.

## Reproduce the breakdown

Unpack the two `career-trends-released-474-*` and two `career-trends-escape-trial-*` artifacts from the full-escape run and both `career-trends-first-wrap-*` artifacts from the first-wrap run into one parent folder. Then run the reducer against that folder. The same raw reports reproduced both earlier comparison summaries byte for byte before this breakdown was calculated. [Reducer](contact-depth.py)

```sh
python3 -B Tools/Experiments/RushingCareerDrift/contact-depth.py /path/to/artifacts
```
