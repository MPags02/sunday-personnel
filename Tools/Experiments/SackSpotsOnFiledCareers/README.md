# Where sacks ended in two saved careers

The moving-passer prototype from [1145e87](https://github.com/MPags02/sunday-personnel/commit/1145e87) was replayed on the original Bayou and independent-league game inputs. The second test played two complete careers from their 4883104 Windows release checkpoints. The first comparison holds game state and the football matchups fixed. The careers allow field position, subsequent decisions, personnel, scores and injuries to respond to the changed spot. Neither test changes the general manager's authority. [Results and named plays](../../../docs/playtests/sack-loss-on-two-filed-careers.json)

## Exact plays

The 34 archived fixtures and seven additional seeds per fixture produced 20,658 counted pass plays and 1,429 sacks. Every pass retained its result and pressure status. Every non-sack retained its yardage. Average loss went from 5.98 to 7.36 yards. Losses of ten or more went from zero to 255 (17.8%), and losses of two or fewer from four to 73 (5.1%). The corresponding 2021–25 regular-season NFL figures were 6.57 yards, 18.1% and 15.5% on 5,709 clean sacks. On Leandro Bishop's original 101 sacks, the same finishers took him down for 774 yards instead of 592. In week four Amari Rivera's third-down sack moved from three yards to fourteen on the identical block against Kofi Gray.

Twenty-three simulated finishes rounded to or beyond the goal line. Two of those physically finished on the field of play. Isaiah Hale stopped Bishop 2.62 yards behind the line from his own three. Liam Marín stopped him 7.63 yards behind the line from his own eight. This is a separate goal-plane rounding defect in the prototype.

## What the real short sacks look like

On 421 official, penalty- and fumble-free sacks with usable tracking in the 2021 regular-season sample, the first assigned rusher entering a 2.5-yard radius was often different from the eventual finisher. On the 35 losses of at most two yards, the QB's median displacement after that first threat was 5.15 yards toward the line. Eight of the 31 with named sack grades credited the initial rusher. On the 102 losses of ten or more, the median movement was 2.70 yards away from the line and 71 credited the initial rusher. This records proximity and PFF sack grades. It cannot establish the QB's intention or prove a broken tackle.

Rashan Gary approached Jimmy Garoppolo after 1.5 seconds with the ball 4.28 yards behind the line. Preston Smith finished a zero-yard sack at 5.3. Odafe Oweh reached Drew Lock first, and Justin Houston stopped him near the line for a one-yard loss. On the other end, Nick Vigil approached Joe Burrow 1.8 seconds into the play with Burrow only 5.14 yards behind the line. Vigil finished the play, which was officially a 12-yard loss. Tracking player centers can differ from the official ball spot. [NFL Big Data Bowl](https://operations.nfl.com/gameday/analytics/big-data-bowl/) · [Play IDs and measurements](../../../docs/playtests/sack-loss-on-two-filed-careers.json)

## Ordinary Windows careers

Both 4883104 control seasons and both prototype seasons reached week 19 with 17 gamebooks and were reopened in the ordinary Windows engine. Each book's individual sack counts reconciled to its plays, and the last week's film opened again. Bayou's Leandro Bishop took 81 sacks on 442 attempts in the released simulation and 96 on 468 in the prototype. In the independently generated 2026 career, opening-club QB Amari Bernard took 28 on 691 attempts and 23 on 634. Across the 34 user-club games, releases recorded 113 sacks, one short and zero long. The prototype recorded 116, nine short and 23 long. These season lines include all downstream effects. They cannot be used as a same-snap pressure recognition test.

The moving spot restores deep losses, but it raises the mean too far and still misses shallow finishes after a passer gets away from the first threat. This evidence supports retaining the prototype for continued work.

## Reproduction

Generate the same-snap peer with `python generate.py MatchedSpot.swift`. Compile it with Swift's testable module for the historic runtime 7cb66e1. Supply an input and 8 as the number of seeds. The generator imports the candidate's actual pass resolver and observes the physical point of control. It omits the auxiliary second-read display flag, which is owned by the original game's book. The independent input also checks the saved score and play count of every filed game. [Bayou input](https://github.com/MPags02/sunday-personnel/tree/d73669f/Tools/Experiments/BayouPassProtection) · [Independent input](https://github.com/MPags02/sunday-personnel/blob/84522f3/Tools/Experiments/EarlyPressureWindows/independent-fixtures.ndjson)

```text
MatchedSpot fixtures.ndjson 8
python trajectory.py TRACKING_DIRECTORY play_by_play_2021.csv.gz roster_2021.csv
python season.py PersonnelEngine.exe NEW_DIRECTORY --career opening.career
python reopen.py NEW_DIRECTORY PersonnelEngine.exe 3027210
python season.py PersonnelEngine.exe SECOND_DIRECTORY --seed 91327
python reopen.py SECOND_DIRECTORY PersonnelEngine.exe 1
```
