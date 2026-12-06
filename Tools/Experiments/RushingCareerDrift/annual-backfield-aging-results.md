# Annual backfield aging and six-season rushing drift

With the annual backfield aging change, designed rushing fell from 3.944 to 3.733 yards per carry by season six. It fell to 3.668 with seasonal fatigue alone. The average paired improvement was 0.068 yards per carry across eight careers (95% seed-resampled interval −0.133 to +0.227). Six paired careers improved relative to the control, and all eight still lost rushing efficiency from season one to six. [#381](https://github.com/MPags02/sunday-personnel/issues/381)

Both arms begin with the same public engine at `d120809e` and include the two late-season fade commits, `fdf40c22` and `e009fcb7`. The control is `f562720e`. The treatment, `a68becf8`, adds Claude's existing `0d84245a` change. It removes the extra annual backfield wear for players whose individual ceilings already govern aging. The two trees differ only in one aging expression and its focused regression. The observer and analysis verified every first-season report field recorded before the first offseason, including 2,176 matching game tuples. Each arm covers 48 seasons and 13,056 regular-season games. All 19 focused tests passed, including the two unchanged pressure references. [Observer](https://github.com/MPags02/sunday-personnel/commit/6f227a46992d299e7b253460abb7c32d0433b6d0) · [Hosted run and reports](https://github.com/MPags02/sunday-personnel/actions/runs/47703923640)

## Carry outcomes by season

The arrows show control to treatment in the same season. The 675,645 control and 677,527 treatment designed carries exclude kneels and scrambles. A stuffed carry gained zero yards or less.

| Season | Designed YPC | Ordinary handoff YPC | Stuffed | 10+ yards | 20+ yards |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 3.944 → 3.944 | 3.853 → 3.853 | 21.12% → 21.12% | 10.31% → 10.31% | 2.69% → 2.69% |
| 2 | 3.865 → 3.936 | 3.775 → 3.841 | 21.37% → 21.11% | 10.09% → 10.31% | 2.59% → 2.64% |
| 3 | 3.888 → 3.887 | 3.805 → 3.794 | 21.00% → 21.04% | 10.22% → 10.21% | 2.60% → 2.52% |
| 4 | 3.856 → 3.899 | 3.773 → 3.836 | 21.35% → 21.09% | 10.05% → 10.22% | 2.54% → 2.58% |
| 5 | 3.718 → 3.800 | 3.638 → 3.719 | 21.90% → 21.63% | 9.59% → 9.88% | 2.37% → 2.43% |
| 6 | 3.668 → 3.733 | 3.592 → 3.653 | 22.47% → 22.11% | 9.49% → 9.72% | 2.36% → 2.40% |

The difference in the two changes from season one to six is shown for each seed. The intervals resample the eight paired careers 10,000 times and weight each seed equally. The ordinary handoff estimate was +0.062 yards per carry (95% interval −0.137 to +0.227).

| Seed | Common season-one YPC | Control season-six YPC | Treatment season-six YPC | Paired change |
| --- | ---: | ---: | ---: | ---: |
| 381021 | 3.950 | 4.041 | 3.489 | -0.553 |
| 381047 | 4.008 | 3.636 | 3.947 | +0.311 |
| 381073 | 3.705 | 3.515 | 3.647 | +0.132 |
| 381091 | 4.106 | 3.727 | 3.888 | +0.161 |
| 381107 | 4.070 | 3.566 | 3.689 | +0.123 |
| 381131 | 3.922 | 3.905 | 3.787 | -0.118 |
| 381163 | 3.998 | 3.573 | 3.746 | +0.173 |
| 381191 | 3.785 | 3.351 | 3.663 | +0.312 |

## Season-six backfield by age

Carry shares use designed carries attributed to a running back. Speed and ratings use the opening roster. Each club contributes its first running back on the opening depth chart to the starter count. Counts are summed across the eight careers.

| Age | Share of RB carries | RB yards per carry | Mean opening speed | Opening starters | Opening backs rated 85+ |
| --- | ---: | ---: | ---: | ---: | ---: |
| under 25 | 23.26% → 21.51% | 3.488 → 3.564 | 59.93 → 58.84 | 53 → 44 | 3 → 5 |
| 25–29 | 56.80% → 56.93% | 3.716 → 3.743 | 62.69 → 63.45 | 151 → 156 | 20 → 24 |
| 30 and older | 19.95% → 21.56% | 3.300 → 3.398 | 52.04 → 55.11 | 52 → 56 | 5 → 7 |

The pooled share of designed running-back carries for backs aged 30 or older rose by 1.61 percentage points in season six. The mean paired improvement was 1.58 points (95% interval −2.13 to +5.88), with three seeds higher. The largest increase was 14.03 points in seed 381131. The paired change in average opening speed across all backs was +0.66 (95% interval −0.84 to +2.09). Older backs had better pooled speed and production in the treatment sample, and the eight-career comparison leaves the size of the effect uncertain.

From the second season onward, the arms can have different games, drafts, same-age players and workload. These results measure the effect of the annual aging change across full careers. They leave the remaining decline unresolved. The earlier run-contact study used different engine revisions and remains a separate comparison. [Run-contact results](https://github.com/MPags02/sunday-personnel/blob/7d565bbf/Tools/Experiments/RushingCareerDrift/released-run-contact-career-trends.md)

## Carry share and efficiency from season one to six

Changes in yards per carry within the recorded age bands account for 0.252 of the 0.255 pooled decline among running backs under seasonal fade alone. They account for 0.202 of the 0.205 decline with the annual aging change. In both arms the shift in carry shares across the three age bands accounts for about 0.002 yards per carry. Backs age 30 and older took 9.47% of running-back carries in the first season and 19.95% and 21.56% in the two sixth-season arms.

| Arm | Season-one RB YPC | Season-six RB YPC | Total change | Carry-share contribution | Within-age contribution |
| --- | ---: | ---: | ---: | ---: | ---: |
| Seasonal fade alone | 3.835 | 3.580 | −0.2546 | −0.0023 | −0.2523 |
| Seasonal fade and annual aging change | 3.835 | 3.630 | −0.2046 | −0.0023 | −0.2023 |

This split uses only designed carries attributed to a running back. Both arms contain 104,614 of those carries in season one. In season six the control contains 104,867 and the treatment contains 105,228. Within each age band, the carry-share contribution multiplies its share change by its average yards per carry across the two endpoints. The within-age contribution multiplies its yards-per-carry change by its average share. The two sums reconcile to the total change in every pooled arm and individual career.

Across the eight treatment careers, the mean within-age contribution was −0.211 yards per carry (95% resampled interval −0.321 to −0.114). It fell in all eight careers. The mean carry-share contribution was +0.006 (95% interval −0.017 to +0.032). Relative to the control, the paired improvement within age bands averaged +0.052 (95% interval −0.172 to +0.237). These estimates weight each career equally and use 10,000 resamples of the matched seeds.

The within-age contribution includes changes in the players taking the carries, their offensive lines, the defenses they face and the situations in which they run. The remaining decline shows up within every pooled age band. The three-band workload split leaves the source of that decline open. [Hosted source reports](https://github.com/MPags02/sunday-personnel/actions/runs/47703923640)
