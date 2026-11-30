# Who could have played the second tight-end spot?

Twenty GM careers played 340 regular-season games on the game source recorded in the [shipped franchise-tag verification](https://github.com/MPags02/sunday-personnel/blob/42b0863/docs/playtests/franchise-tag-before-and-after-two-extensions.json). Eight took the first offer for the seed. Twelve chose three actual offers in each of four offensive schemes. Each snap contributes once to its team's totals.

| Actual offensive personnel | First eight offers | Twelve offers across schemes |
| --- | ---: | ---: |
| Scrimmage snaps with two known healthy pregame tight ends on the field | 4,037 | 3,739 |
| Starter playing and a third tight end eligible | 3,141 | 3,402 |
| Reserve scored at least 5 points better as an in-line blocker than the starter's partner | 632 | 1,602 |
| Same gain, and at most 3 points lost as a receiving tight end | 3 | 785 |

Those 785 snaps all came from two clubs. Port Union's third tight end Carlos Nelson scored 5 points higher than Easton Myers for blocking and 4 higher for receiving. Blue Ridge's third tight end Silas Finch was 9.6 points ahead of Jonathan Ford for blocking and 2.4 points behind for receiving. Both pairings were available in their opening game. For most of the other clubs a stronger blocker cost meaningful receiving skill. These are repeated opportunities with particular rosters, not independent players.

The observer keeps the lead healthy tight end on the field. It compares his actual partner to a pregame teammate who remained on the club and had no recorded injury before the snap. It uses the game's existing in-line and receiving execution grades. The gamebook does not record fatigue for players on the sideline. A player qualifying here can still need rest. The five- and three-point bands are descriptive thresholds, not coach instructions.

The failed protection trial and this study answer different questions. Reserving the protector before the primary read reduced the simulated frequency of two-tight-end formations with a seldom-targeted end. This lineup study finds some teams can use another blocker at little cost, while others must give up a valuable receiver. A coaching trial should preserve the first tight end, account for fatigue and the down, and measure individual jobs plus subsequent team outcomes. [Playtest discussion and twenty paired seasons](https://github.com/MPags02/sunday-personnel/issues/104#issuecomment-7295281516)

Compile main.swift against a testing-enabled PersonnelCore library and pass an included job list and an output filename. Both job files use ordinary career interview indices. Results include the game situation, named players and offensive depth order.

```sh
./tight-end-reserves jobs-openings.json new-openings.json
./tight-end-reserves jobs-all-schemes.json new-all-schemes.json
```
