# Sack-rate decline after the released personnel calls

The new personnel calls left the first two seasons' sack-rate drop almost where it was. Before #420, the average of eight careers fell from **8.060% to 7.108%** between seasons one and two. After #420, it fell from **8.092% to 7.148%**. By season six, the rates were **6.219%** and **6.278%**, respectively. The new release still shows a decline of 1.813 percentage points across the six seasons. [Previous release replay](https://github.com/MPags02/sunday-personnel/actions/runs/47919113283) · [Personnel release replay](https://github.com/MPags02/sunday-personnel/actions/runs/47979909257)

The two releases used the same opening roster skill totals and the same career seeds, with 48 completed seasons and 13,056 regular-season games per release. Public 838e47a2 supplied the new replay. The later public roster-sort release 26b041c2 has the same game engine sources. The new release changed the club's run/pass decisions and its use of two-back personnel, so the comparison measures the combined release rather than individual play calls.

| Season | Before attempts | After attempts | Before sacks | After sacks | Before sack rate | After sack rate | Paired rate change, pp [95% interval] |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 135,871 | 138,994 | 11,906 | 12,234 | 8.060% | 8.092% | +0.032 [-0.212, +0.308] |
| 2 | 136,800 | 140,056 | 10,473 | 10,790 | 7.108% | 7.148% | +0.040 [-0.293, +0.390] |
| 3 | 138,995 | 141,975 | 10,126 | 9,769 | 6.792% | 6.437% | -0.355 [-0.799, +0.120] |
| 4 | 139,359 | 143,690 | 10,036 | 10,119 | 6.712% | 6.578% | -0.135 [-0.637, +0.344] |
| 5 | 140,918 | 143,825 | 10,043 | 9,964 | 6.651% | 6.469% | -0.181 [-0.743, +0.391] |
| 6 | 142,378 | 145,647 | 9,449 | 9,772 | 6.219% | 6.278% | +0.060 [-0.504, +0.595] |

| Time window | Before, pp | After, pp | Change in the trend, pp [95% interval] |
| --- | ---: | ---: | ---: |
| Seasons 1–2 | -0.951 | -0.944 | +0.008 [-0.271, +0.264] |
| Seasons 1–6 | -1.841 | -1.813 | +0.027 [-0.477, +0.539] |

| Sack count change per club-game | Pass volume [95% interval] | Sack rate [95% interval] |
| --- | ---: | ---: |
| After release minus before, season one | +0.065 [+0.030, +0.093] | +0.011 [-0.072, +0.106] |
| After release minus before, season six | +0.052 [+0.025, +0.079] | +0.023 [-0.177, +0.212] |
| After release, season six minus season one | +0.071 [+0.039, +0.101] | -0.637 [-0.773, -0.487] |

Official opportunities are pass attempts plus sacks. Rates are averaged over careers, while attempt and sack counts are pooled. The intervals resample eight paired careers 10,000 times. Pass volume and the rate contributions add to the change in sacks per club-game before rounding. The earlier matched recognition-and-escape experiment used d4230fb2 and remains separate from this comparison. [Earlier matched experiment](early-pressure-results.md)

Run the reducer using the four checksum-verified cohort directories. Their artifact digests are in the [rushing report for these same careers](https://github.com/MPags02/sunday-personnel/blob/9664c2bb6745f83c225a3b3c7bba8b2665d01427/Tools/Experiments/RushingCareerDrift/released-personnel-results.md).

```sh
python3 -B Tools/Experiments/SacksAcrossSeasons/released-personnel-sacks.py /path/to/artifacts
```
