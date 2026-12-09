# Where single-season records rose after the passing changes

Four matched seeds, 64511 through 64514, ran for 16 seasons on each revision. Each engine covered 17,408 regular-season games. A crossing means at least one player exceeded the issue's threshold in that category and season.

| #436 threshold | Before the changes | After route depth | After rush, protection and clock |
| --- | ---: | ---: | ---: |
| Passing yards | 0 | 0 | 5 |
| Receptions | 3 | 5 | 3 |
| Receiving yards | 1 | 1 | 9 |
| Made field goals | 7 | 11 | 14 |
| All crossings | 11 | 17 | 31 |
| Crossings after career season four | 10 | 16 | 25 |

The route-depth and batted-pass step added six crossings, four from field goals and two from receptions. The mean season-leading passer gained 37.34 yards, and the leading receiver lost 1.94 yards. The next step added 14 net crossings, including all five new passing-yard crossings and eight receiving-yard crossings. No opening season crossed a threshold in any of the three replays.

| Mean change in the season leader after route depth | Total | From opportunity count | From production per opportunity |
| --- | ---: | ---: | ---: |
| Passing yards | +523.53 | +81.70 | +441.83 |
| Receiving yards | +169.72 | +132.92 | +36.80 |
| Made field goals | +1.14 | +1.18 | −0.04 |

Passing yards rose mainly through yards per attempt. Receiving yards rose mainly because leading receivers drew more targets. For field goals, the leading kicker's opportunity component was positive in both steps, +0.32 makes at route depth and +1.18 in the later changes. The corresponding conversion components were −0.01 and −0.04.

The midpoint `74edae0f` includes the #383 route-depth and batted-pass changes. The later step to `88a531fe` includes a longer throw window, pass protection, and end-of-half timeout rules. It measures those production changes together. The next separating comparison can run `a5e053a0`, the rush and throw-window revision before the protection and timeout changes. [Hosted routes and rush comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48306251915)

Both hosted tables reproduced byte for byte after SHA-256 verification of the 12 gamebook ledger ZIPs and the report ZIP. A separate pass over the ledger rows counted all 64 seasons per engine and matched the threshold and age totals. The observer reconciled recorded play statistics with the official season totals. [Prior endpoint comparison](https://github.com/MPags02/sunday-personnel/blob/2285c12d3268325d63a78efdd8b8950b2c77b5d4/Tools/Experiments/SeasonRecordVolume/verified-rush-season-records.md)
