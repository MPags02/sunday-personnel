# Running-back performance across the published rush update

The same eight career seeds ran for six seasons on `7b2b0ee4` and `88a531fe`. Each release has 48 complete regular seasons and 13,056 games. Opening roster skill totals match. Spread is the within-calendar standard deviation corrected for sampling variation in the previous rushing report. The intervals resample whole careers.

| Season | Measure | Before #572 | After #572 | Paired change [95% interval] |
| ---: | --- | ---: | ---: | ---: |
| 1 | Designed-run YPC | 3.990 | 3.999 | +0.009 [-0.056, +0.077] |
| 1 | Running-back YPC | 3.878 | 3.864 | -0.014 [-0.080, +0.055] |
| 1 | Club rushing spread | 0.654 | 0.677 | +0.023 [-0.044, +0.088] |
| 1 | Bottom-quartile YPC | 2.920 | 2.883 | -0.037 [-0.143, +0.075] |
| 1 | 20+ gains per 100 carries | 2.660 | 2.683 | +0.023 [-0.091, +0.147] |
| 1 | Carries per club-game | 22.573 | 22.884 | +0.311 [+0.187, +0.446] |
| 1 | Points per club-game | 18.832 | 20.412 | +1.580 [+1.096, +2.069] |
| 6 | Designed-run YPC | 3.737 | 3.753 | +0.016 [-0.079, +0.117] |
| 6 | Running-back YPC | 3.637 | 3.655 | +0.018 [-0.090, +0.135] |
| 6 | Club rushing spread | 0.485 | 0.490 | +0.005 [-0.087, +0.113] |
| 6 | Bottom-quartile YPC | 2.911 | 2.923 | +0.011 [-0.114, +0.119] |
| 6 | 20+ gains per 100 carries | 2.380 | 2.385 | +0.005 [-0.154, +0.147] |
| 6 | Carries per club-game | 22.715 | 22.942 | +0.227 [-0.022, +0.503] |
| 6 | Points per club-game | 18.950 | 21.517 | +2.566 [+1.874, +3.356] |

| Year six minus year one | Before #572 | After #572 | Paired change [95% interval] |
| --- | ---: | ---: | ---: |
| Designed-run YPC | -0.253 | -0.246 | +0.007 [-0.102, +0.102] |
| Running-back YPC | -0.241 | -0.209 | +0.032 [-0.085, +0.141] |
| Club rushing spread | -0.169 | -0.187 | -0.019 [-0.136, +0.100] |
| Bottom-quartile YPC | -0.009 | +0.040 | +0.048 [-0.110, +0.210] |
| 20+ gains per 100 carries | -0.280 | -0.298 | -0.018 [-0.234, +0.166] |
| Carries per club-game | +0.142 | +0.058 | -0.084 [-0.343, +0.204] |
| Points per club-game | +0.119 | +1.104 | +0.986 [+0.343, +1.579] |
| YPC before or without charted contact | -0.132 | -0.116 | +0.016 [-0.050, +0.077] |
| YPC from held charted contact | -0.044 | -0.033 | +0.011 [-0.014, +0.032] |
| YPC from escaped charted contact | -0.066 | -0.060 | +0.005 [-0.051, +0.070] |
| Escapes per 100 charted carries | -0.507 | -0.376 | +0.131 [-0.520, +0.775] |
| Rated power of RB carriers on designed runs | -0.302 | +0.716 | +1.018 [-0.008, +2.015] |
| Rated speed of RB carriers on designed runs | -5.643 | -5.326 | +0.317 [-1.405, +2.099] |

| Career age | Designed-run YPC before | Designed-run YPC after | RB YPC before | RB YPC after |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 3.990 | 3.999 | 3.878 | 3.864 |
| 2 | 3.976 | 3.940 | 3.850 | 3.820 |
| 3 | 3.929 | 3.932 | 3.824 | 3.827 |
| 4 | 3.873 | 3.874 | 3.775 | 3.763 |
| 5 | 3.721 | 3.783 | 3.624 | 3.679 |
| 6 | 3.737 | 3.753 | 3.637 | 3.655 |

## Remaining rushing gaps

The lower quarter of club rushing remained near 2.9 YPC in seasons one and six. Corrected
club spread was 0.677 in the opening season and 0.490 by season six, above the approximate
0.2–0.3 NFL range used by [#314](https://github.com/MPags02/sunday-personnel/issues/314).
The paired interval for the release's effect on spread includes zero at both ages.

On the updated engine, designed-run YPC declined by 0.246 over six seasons. Running-back
YPC fell by 0.209. Carries before or without charted contact accounted for 0.116 yards of the
running-back decline, with 0.033 from held contacts and 0.060 from escaped contacts. The
sampled running backs lost 5.326 speed points across the six seasons. The split describes
what was recorded in each career, while the [earlier same-handoff replay](https://github.com/MPags02/sunday-personnel/blob/1c15f5a0e43b12c89846ba1075ba9772f7d287f0/Tools/Experiments/RushingCareerDrift/verified-fixed-handoff-speed.md)
held the calls and players fixed when measuring speed's direct effect. The current age
curve leaves [#381](https://github.com/MPags02/sunday-personnel/issues/381) open.

The scoring environment changed materially. Points per team-game rose by 1.58 in the
opening season and 2.57 in season six. Rushing volume and play context can shift alongside
that change. These are matched full-career comparisons across the published release,
with same-play experiments used separately to examine a particular mechanic.

## Reproduction

The [published-release replay](https://github.com/MPags02/sunday-personnel/actions/runs/48251401011)
also reconciled official passing on all fixtures and repeated the first career per release.
The local reducer verified opening skill totals, corrected spread and the complete set of
career-season ledgers. Its contact components sum back to running-back YPC in every ledger.
It used the existing career reader at
[`fcd4c3dc`](https://github.com/MPags02/sunday-personnel/blob/fcd4c3dc1f13a9931f405b6bd9a12537a845934a/Tools/Experiments/RushingCareerDrift/compare-escape-careers.py).

| Arm | Cohort | Artifact ID | ZIP SHA-256 |
| --- | --- | ---: | --- |
| Before | First four | 16260995971 | `2ebe585f6fb89367ef3ab22bf407a36893782eb4e4f9db38d0111eff34b7431f` |
| Before | Second four | 16259687355 | `96086591e4c71ec04b7387e4013c20c11ca3b74a113199edc0eb0f153df3937a` |
| After | First four | 16261200055 | `7381ef3d1e8542a38cbe429b495e79370590dafe1648be2bfca41f8bb21eadb9` |
| After | Second four | 16260920360 | `4afc07934e519c349c4f6cba9b7a4e884ff5d4303549cc4a52040e35333ac755` |
