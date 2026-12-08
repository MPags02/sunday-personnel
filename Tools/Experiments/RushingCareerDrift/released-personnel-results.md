# Six-season rushing after the released personnel calls

Designed-run yards per carry declined from 4.029 to 3.727 in the prior release and from 3.967 to 3.616 after #420. The paired change in the season-one-to-six trend was -0.049 YPC, with a career-cluster interval of [-0.203, +0.095]. The decline persists after the new personnel calls. The interval leaves the size of any change in the decline uncertain. [Prior release replay](https://github.com/MPags02/sunday-personnel/actions/runs/47919113283) · [Personnel release replay](https://github.com/MPags02/sunday-personnel/actions/runs/47979909257)

By season six, bottom-quartile club YPC averaged 2.770 after #420 versus 2.871 on the earlier release. Running-back handoffs averaged 22.754 per club-game versus 23.315. Of the 0.111-YPC drop in season-six designed runs between releases, 0.004 came from shifting the shares of the four run types and 0.107 came from changes in yards per carry within those types. The run types are option handoffs, other handoffs, quarterback keeps and sneaks. Personnel packages and matchup contexts can vary within each type.

The eight seeds yielded 48 completed regular seasons and 13,056 games per release. Opening roster skill totals match across releases. The hosted run repeated seed 381021 and required the six ledgers to match byte for byte. The comparison traces the combined shipped change, including run/pass calls and second-back usage. Each engine runs its own career after the opening roster. It also completes a separate comparison from the earlier first-wrap variant, which remains outside the release queue.

| Measure | Old season 1 | New season 1 | Old season 6 | New season 6 | Change in six-season trend [95% interval] |
| --- | ---: | ---: | ---: | ---: | ---: |
| Club rushing spread | 0.670 | 0.674 | 0.503 | 0.524 | +0.018 [-0.0992, +0.1355] |
| Bottom-quartile YPC | 2.931 | 2.859 | 2.871 | 2.770 | -0.028 [-0.2664, +0.2046] |
| Running-back YPC | 3.897 | 3.847 | 3.620 | 3.524 | -0.046 [-0.2075, +0.1045] |
| Designed-run YPC | 4.029 | 3.967 | 3.727 | 3.616 | -0.049 [-0.2029, +0.0946] |
| Carries per club-game | 23.407 | 22.789 | 23.315 | 22.754 | +0.057 [-0.3337, +0.4375] |
| 20+ gains per 100 carries | 2.694 | 2.601 | 2.344 | 2.279 | +0.026 [-0.1785, +0.2298] |
| YPC before or without charted contact | 1.797 | 1.763 | 1.661 | 1.623 | -0.004 [-0.0801, +0.0732] |
| First-contact depth (yards) | 1.071 | 1.067 | 1.032 | 0.983 | -0.044 [-0.0826, +0.0001] |
| Contact depth recorded (%) | 89.392 | 89.506 | 90.038 | 90.072 | -0.080 [-0.6636, +0.3738] |

| Designed-run YPC comparison | Run mix | YPC within each run type |
| --- | ---: | ---: |
| New minus old in season 1 | -0.006 [-0.0143, +0.0031] | -0.055 [-0.1086, +0.0072] |
| New minus old in season 6 | -0.004 [-0.0157, +0.0092] | -0.107 [-0.2389, +0.0104] |
| Old season 6 minus season 1 | -0.029 [-0.0503, -0.0112] | -0.272 [-0.3607, -0.1785] |
| New season 6 minus season 1 | -0.027 [-0.0346, -0.0183] | -0.325 [-0.4352, -0.2154] |

Club spread is the sampling-corrected dispersion of club yards per running-back handoff. The running-back rows use regular-season RB handoffs. The two explicit contact-depth rows use the wider handoff set, which includes non-backs. The four exclusive run types sum to official observer totals for runs and yards in every season. The two rate contributions use average end-point shares and rates and add to the observed YPC change before rounding. Confidence intervals resample eight paired careers 10,000 times.

Unpack the four cohort directories from the hosted runs into one folder. The reducer rechecks their complete pairing and carry totals. The verified archive digests were `8b235f8afc3ed1f804845fd62ab46b31e056586bd9394989fd82e1facf5d3a8b` and `67856d3008db5d43349759cc3e8ff1c3ba4541af2f87a4feef365db7bb307c34` before #420, and `a5aef075e80d2f6267340198f61de6d61c2ab2dd6f32b2cfcd856b8ecb49c462` and `59d74c07dcfb0dc00542de569def8467cf015d7da522edc4b7c966841de66535` after it.

```sh
python3 -B Tools/Experiments/RushingCareerDrift/released-personnel-comparison.py /path/to/artifacts
```
