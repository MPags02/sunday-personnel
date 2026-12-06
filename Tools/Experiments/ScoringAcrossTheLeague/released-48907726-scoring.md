# Opening-season scoring on the current released engine

The replay uses public `48907726` and the same 24 original and 24 independent seed calendars as the earlier b118 study. Both repeated first calendars matched exactly. The results reconcile 13,056 simulated games, 1,536 club-seasons and 816 featured games. The full schedules supply scores and player totals. The featured games supply possession and down-by-down measures. [Hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/47599007458) · [Earlier b118 comparison](https://github.com/MPags02/sunday-personnel/blob/b4a21c8b9e976477bcebf2927f354e4f1b6e3e0e/Tools/Experiments/ScoringAcrossTheLeague/README.md)

| Measure | Original seeds at b118 | Original seeds current | Independent seeds at b118 | Independent seeds current |
| --- | ---: | ---: | ---: | ---: |
| Points per club-game | 21.04 | 20.58 | 21.42 | 21.07 |
| Punts per club-game | 3.86 | 4.40 | 3.85 | 4.30 |
| Passing touchdowns per club-game | 1.37 | 1.28 | 1.39 | 1.35 |
| Rushing touchdowns per club-game | 0.89 | 0.89 | 0.93 | 0.91 |
| Field goals made per club-game | 1.59 | 1.55 | 1.56 | 1.52 |
| Club-seasons below 200 points | 21 | 41 | 32 | 32 |
| Club-seasons below 236 points | 56 | 102 | 70 | 88 |
| Tenth-percentile season points | 245 | 224 | 239 | 232 |
| Lowest season points | 102 | 61 | 84 | 109 |
| First- or second-down yards per snap | 5.15 | 4.80 | 5.27 | 4.90 |

Club-seasons below 200 increased from 53 to 73, with 53 in the current weakest opening-roster quartile. The lowest original-seed club was still the Tidewater Ospreys on seed 813884, now at 61 points over 17 games. The lowest independent-seed club was the Big Bend Rooks on seed 914355, with 109 points. Average points fell in both seed groups, and the archived 2024 NFL comparison is 22.91 points per club-game.

| Featured-drive measure | Archived NFL sample | Original seeds current | Independent seeds current |
| --- | ---: | ---: | ---: |
| Drives with a red-zone snap per club-game | 3.20 | 2.96 | 3.03 |
| Touchdowns per drive with a red-zone snap | 56.8% | 60.3% | 58.1% |
| Third-down conversion | 38.8% | 38.9% | 40.2% |
| Touchdowns per club-game outside those red-zone drives | 0.53 | 0.39 | 0.41 |

Early-down efficiency fell in both samples. The two featured samples average 4.80 and 4.90 yards per early-down snap, down from 5.15 and 5.27 on b118 and below 5.40 in the archived NFL sample. Third-down conversions and red-zone conversion rates are still at or above the archived comparison. These matched seasons compare released engines with multiple intervening changes. They identify the part of the drive to investigate, while the unit swaps can distinguish causes on the current engine. [Archived NFL drive methods](https://github.com/MPags02/sunday-personnel/tree/5f790cf8/Tools/Experiments/ScoringAcrossTheLeague)

## Matched substitutions for Tidewater and Big Bend

The observer replayed each club's 17 regular-season matchups with eight fixed draws per matchup. Every arm played 136 games. The donor was a stronger, unscheduled club with the same offensive scheme. The groups use existing roster ratings and game rules. Each arm replaces only the selected players or the coaching plan. These replays start from opening rosters and report their own control, while the complete calendar above includes roster churn and accumulated injuries. [Hosted unit controls](https://github.com/MPags02/sunday-personnel/actions/runs/47600909852)

| Substitution | Tidewater points per game | Tidewater early-down yards per snap | Big Bend points per game | Big Bend early-down yards per snap |
| --- | ---: | ---: | ---: | ---: |
| Current roster | 4.44 | 2.00 | 10.40 | 3.79 |
| Offensive line | 4.53 | 2.23 | 10.74 | 4.01 |
| Receivers and tight ends | 7.91 | 3.03 | 10.10 | 3.67 |
| Quarterbacks | 7.60 | 3.22 | 12.07 | 3.98 |
| Running backs | 5.07 | 2.08 | 15.01 | 4.39 |
| Coach's plan | 4.07 | 1.92 | 11.01 | 3.93 |
| Whole offense | 15.35 | 4.29 | 16.93 | 4.72 |

Tidewater's largest individual scoring gains came from its receivers and quarterbacks. Big Bend gained the most from its running backs. Replacing the whole offense raised Tidewater from 4.44 to 15.35 points and Big Bend from 10.40 to 16.93. The coach's plan alone moved Tidewater down by 0.37 and Big Bend up by 0.60. These two clubs point to different ways a weak offense can end up in the tail. The comparison supports work on the specific early-down mismatches before changing scoring across the league.
