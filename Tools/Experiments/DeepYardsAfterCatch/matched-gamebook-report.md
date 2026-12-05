# Deep catches with room to run

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47475241958) covered 6,528 regular-season games per arm, paired by seed and career season. The projected arm applies only Claude's #354 safety-helper change to public b95. Its decrease in credited tackle help leaves the deep receiving-yardage gap in place.

| Air yards and remaining field | Public b95 mean YAC | Projected #354 mean YAC | NFL 2021–24 mean YAC |
| --- | ---: | ---: | ---: |
| 20–29 | 4.95 | 4.95 | 5.27 |
| 20–29 with at least 10 yards left | 5.92 | 5.93 | 6.11 |
| 30+ | 4.40 | 4.42 | 6.59 |
| 30+ with at least 10 yards left | 5.81 | 5.80 | 8.42 |

Among catches of 30 or more air yards with at least 10 more yards available, 19.7% gained 10 more yards on the public engine and 19.3% on the safety-help projection. The [NFL play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp) shows 31.0%. The share gaining 20 more was 6.9% in both arms and 12.7% in the NFL data. At 20–29 air yards with the same field limit, 19.2% on public b95 and 18.5% in the NFL data gained at least 10 more. Changes to the run after the catch should preserve this range.

The totals in `matched-gamebook-results.json` use final gamebook completions. The first pursuit observer also counted scouting simulations while a regular-season week was being advanced. Its pursuit records are excluded from this report. The [reconciled contact replay](https://github.com/MPags02/sunday-personnel/actions/runs/47476469265) matches pursuit samples to final credited completions and compares the existing open-window result with the same run calculated from the assigned marker's actual spot.
