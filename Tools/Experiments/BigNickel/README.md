# Nickel safety snap usage

The big-nickel package keeps the two boundary corners and two high safeties and gives the slot to a reserve safety. The coordinator compares the available corner and safety's slot skills and recent wear. Two tight ends put additional weight on playing through contact and a passing down puts more weight on closing speed. The gamebook can identify the slot as a safety assignment.

## Paired replay

Eight schedules of 272 games use the same opening rosters, matchups and starting seeds per arm. The live scrimmage replay reconciles all eleven defenders on every counted snap and tests the slot, outside and high assignments on every charted big-nickel play. The position shares rank players by the number of defensive snaps within each club-game. The top two rows are combined player-shares of two jobs. [Run 47496315999](https://github.com/MPags02/sunday-personnel/actions/runs/47496315999)

| Measure | Released `12fa665a` | Big nickel `dae279cf` | NFL reference |
| --- | ---: | ---: | ---: |
| Third corner | 80.96% | 64.76% | 58.33% |
| Third safety | 11.23% | 29.02% | 28.47% |
| Two most-used corners, combined | 194.07% | 193.62% | — |
| Two most-used safeties, combined | 193.07% | 193.50% | — |
| Two corners and three safeties among nickel looks against two ends | 0.00% | 41.85% | 34.11% |
| Two corners and three safeties among nickel looks against three receivers | 0.00% | 23.40% | 16.15% |
| Points per club-game | 22.52 | 22.24 | — |
| Sacks per dropback | 6.42% | 6.62% | — |
| Yards per designed run | 4.29 | 4.29 | — |

The rank comparison uses Pro Football Reference's 2023–24 regular-season game snap shares. The participation comparison uses 2023 FTN records for NFL 11 and 12 personnel. It identifies five-defensive-back lineups from the recorded players' positions. The recorded positions identify the personnel combination on each snap. [Pro Football Reference snap counts via nflverse](https://nflreadr.nflverse.com/reference/load_snap_counts.html) · [FTN Data via nflverse participation](https://nflreadr.nflverse.com/reference/load_participation.html)

The change gets the third safety's usage close to the NFL rate and closes part of the third corner gap in both cohorts. It calls the three-safety package more often than the FTN sample against both formations. Sacks per dropback rose by 0.20 percentage points and rushing yards per designed run moved by 0.005.

All 46 focused cases passed, including the existing tackle and unblocked pressure references. The package regression checked the reserve safety, both pairs of starters, the box and passing looks, an injured reserve, and a gamebook written before the slot was recorded. The patch applies after the active release and the independently replayed queue. [Focused tests](https://github.com/MPags02/sunday-personnel/actions/runs/47496315999/job/145600124976)
