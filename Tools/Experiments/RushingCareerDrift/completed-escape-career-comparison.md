# Running-back escape calibration over six seasons

The [completed career comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47919113283) follows eight matched seeds on released #474 and the [tested escape review](https://github.com/MPags02/sunday-personnel/commit/933714f458fe40255a0db9a61a43406463d6a401). Each engine completed 48 seasons and 13,056 regular-season games. Both started with identical opening roster skill summaries for every seed. A full control career repeated byte for byte. The [paired data](escape-career-results.json) includes all 48 backfield comparisons and intervals that resample the eight matched careers.

| Measure | Season 1 control | Season 1 trial | Season 6 control | Season 6 trial |
| --- | ---: | ---: | ---: | ---: |
| Sampling-corrected club rushing spread | 0.670 | 0.561 | 0.503 | 0.432 |
| Bottom-quartile club YPC | 2.931 | 3.019 | 2.871 | 2.899 |
| League running-back YPC | 3.897 | 3.835 | 3.620 | 3.544 |
| All designed-run YPC | 4.029 | 3.955 | 3.727 | 3.653 |
| Points per club-game | 18.838 | 18.911 | 18.945 | 19.186 |
| Gains of at least 20 yards per 100 handoffs | 2.694 | 2.652 | 2.344 | 2.151 |
| Fumbles per 100 handoffs | 1.617 | 1.593 | 1.594 | 1.546 |

The trial narrowed club spread in seven of eight opening seasons and six of eight sixth seasons. The season-six paired reduction was 0.071 YPC, with a 95% career-resampled interval of 0.017 to 0.128 YPC smaller. The bottom-quartile gain was 0.088 in season one and 0.028 in season six. The latter interval runs from a 0.106 loss to a 0.174 gain.

League-wide running-back YPC was 0.076 lower in season six, with a paired interval from 0.224 lower to 0.067 higher. Long gains fell by 0.193 per 100 handoffs, with a paired interval of 0.041 to 0.351 fewer. Designed-run YPC fell by 0.302 from season one to season six in both engines, to the precision shown here.

| Contribution to trial minus control running-back YPC | Season 1 | Season 6 |
| --- | ---: | ---: |
| Before or without charted contact | −0.002 | −0.056 |
| After a charted contact held | +0.000 | +0.000 |
| After a charted contact escaped | −0.060 | −0.020 |

The initial difference is concentrated after escapes. In season six, most of the observed YPC gap comes from earlier yardage or runs without charted contact. The categories partition recorded yards. Later rosters, play calls and opponents can differ across the two careers.

Keep this balance change outside the release queue. Season-six spread still exceeds the original 0.289 reference, the bottom-quartile gain is uncertain, and the long-run rate declines. The results leave #381's multi-season decline open. The next comparison should track the long-run cost alongside the weaker clubs and the remaining spread.
