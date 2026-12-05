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

## Full-game test of the assigned marker

[The matched review run](https://github.com/MPags02/sunday-personnel/actions/runs/47477486168) used the same 6,528 games per arm and held the #354 safety-help projection fixed. The candidate's new behavior applies to open, unadjusted throws of at least 30 air yards.

| Gamebook measure | Control | Assigned marker |
| --- | ---: | ---: |
| 30+ air yards, mean YAC | 4.42 | 6.33 |
| 30+ air yards with at least 10 yards left, mean YAC | 5.80 | 8.40 |
| Same catch group, at least 10 YAC | 19.3% | 34.7% |
| Same catch group, at least 20 YAC | 6.9% | 13.0% |
| 20–29 air yards with at least 10 yards left, mean YAC | 5.93 | 5.98 |
| Receiving touchdowns on 30+ air yards per team-game | 0.110 | 0.134 |

YAC with room to run increased in each of the six seeds. All 36 focused checks passed on this source, including the new credited-catch regression and the existing pressure references. The [b161 review](https://github.com/MPags02/sunday-personnel/commit/ab6b70b9915d796a95ce5cdeeeba039fe2891b54) is checked separately with the [released play-call and pressure changes](https://github.com/MPags02/sunday-personnel/actions/runs/47478300246).
