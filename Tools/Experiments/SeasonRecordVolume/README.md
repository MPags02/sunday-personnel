# Single-season record volume

The [matched audit](https://github.com/MPags02/sunday-personnel/actions/runs/47511329349) follows the same four careers over four seasons in each arm. Every arm reconciled 4,352 regular-season games. The simulations use public `61a51fde`, the isolated #358 receiver-rotation preview `45b34d75`, and the #408 kicker-market preview `f4d9dcc7`. The previews are measured separately so their effects are visible.

The main comparison uses 2021–25 NFL regular seasons, which share the game's 17-game schedule. The [nflverse player summaries](https://github.com/nflverse/nflverse-data/releases/tag/stats_player) give the longer 2000–25 context. The five-season sample includes Ka'imi Fairbairn's 44 makes in 2025. [Official 2025 field-goal leaders](https://www.nfl.com/stats/player-stats/category/field-goals/2025/REG/all/kickingfgmade/DESC)

| Median season leader | Released | Receiver rotation | Kicker market | NFL 2021–25 | NFL 2000–25 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Passing yards | 5,021 | 5,003.5 | 5,117.5 | 4,918 | 4,826.5 |
| Receptions | 139 | 130 | 129.5 | 129 | 122 |
| Receiving yards | 1,731 | 1,725 | 1,766.5 | 1,799 | 1,661.5 |
| Made field goals | 43.5 | 41 | 41 | 40 | 36 |

The next table counts players who exceeded the issue's historical marks. Several players can cross a mark in the same season.

| Mark | Released | Receiver rotation | Kicker market |
| --- | ---: | ---: | ---: |
| 5,477 passing yards | 5 | 1 | 2 |
| 149 receptions | 2 | 4 | 1 |
| 1,964 receiving yards | 2 | 4 | 3 |
| 44 made field goals | 7 | 4 | 3 |

The released passing-yard leader had 647 attempts and 7.89 yards per attempt, close to the modern NFL medians of 648 and 7.88. The extra passing records occurred in three of the 16 simulated seasons. The reception leader had 183 targets, compared with 181 in the NFL. The #358 preview lowered the median reception leader but increased the number crossing the reception and receiving-yard marks. Recheck both the typical leader and the upper tail with the released rotation and play-calling changes.

The released field-goal leader attempted a median 47 kicks, compared with 43 in the NFL. His median make rate was 90.6%, compared with 93.0% for the modern NFL leaders. The released league attempted 1.93 field goals per team-game, compared with about 1.97 in the 2021–25 play-by-play. The #408 preview's median leader fell to 44.5 attempts while the league rate rose slightly to 1.95. These results put the focus on how the highest-volume clubs accumulate kicks and how many their starting kicker takes. The next comparison should separate fourth-down kick selection from drive endings and identify the game situations responsible for those extra attempts. [NFL play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

[Aggregated engine measurements](results.json)
