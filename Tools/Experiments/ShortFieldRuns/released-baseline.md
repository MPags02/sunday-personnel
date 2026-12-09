# Designed runs from the 5 to the 9

Issue #594 records 19.3% touchdowns and 2.59 yards per carry on designed runs from these spots in six settled seasons. A separate replay on published 61fd5545 records the result at each spot and separates charts of held contact, escaped contact and uncharted contact. Goals, first contact and five-yard gains use the existing play records.

## NFL comparison

The 2022–24 regular seasons include 1,550 designed runs from the 5 to the 9 after filtering penalties, quarterback scrambles and kneels. They averaged 2.612 yards and scored 205 touchdowns (13.23%). There were 326 carries for zero or negative yards (21.03%) and 383 for at least five yards (24.71%). Of those long carries, 205 scored (53.52%). At the 5 this last conditional rate is necessarily high because five gained yards reach the goal line. The reducer keeps each starting spot so the replay can separate a different mix of starting spots from different outcomes at the same spot.

| Season | Carries | TD | 5+ yards | TD among 5+ yards |
| --- | ---: | ---: | ---: | ---: |
| 2022 | 499 | 67 | 119 | 56.30% |
| 2023 | 522 | 64 | 130 | 49.23% |
| 2024 | 529 | 74 | 134 | 55.22% |
| 2025 comparison | 527 | 79 | 147 | 53.74% |

[NFL play-by-play inputs](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

## Pursuit trace

The existing breakaway race stops at the goal line. Defenders can take their first contact intersection after the runner has cleared the primary safety and progressed beyond the minimum depth. The replay counts how often that gate is open before the end of the run. The count covers calls to the breakaway race whose original projected gain would reach the goal. It is an opportunity count. The actual touchdown and contact counts come from the finished play records.

The hosted replay files each season separately. Its four careers use existing offseason and practice rules, and the reducer reports age two and later by default. The first career is repeated and checked byte for byte. The observer attaches read-only counters in a scratch copy of the released source.

[Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/48350899006)

```sh
python3 reduce.py nfl play_by_play_{2022,2023,2024,2025}.csv.gz
python3 reduce.py simulation seasons.jsonl
```
