# How coordinators scout a two-tight-end set

The GM still chooses the depth chart. When two actual tight ends take the field, the defensive coordinator can use their prior work to choose between a third linebacker and another defensive back. A tight end staying in to block counts as present on a team dropback. A snap he watches from the sideline supplies no receiving evidence. The coordinator makes the substitution before seeing the offensive play call or the quarterback's target.

The league stores up to eight weeks of completed passing plays as target and on-field dropback counts for each tight end, separated by professional club. New careers and older saves start with the tape they have recorded. Both players need at least 40 weighted dropbacks. An offseason or offensive play-caller change reduces the weight of older work. The rate estimate shrinks small samples toward ordinary usage. The size of the change depends on the defensive coordinator's adaptability, the actual two ends in the lineup and distance from the goal line.

The NFL comparison used 2023 and 2024 regular-season play and personnel records. The matched difference was mostly in the fifth defensive back. Six-back personnel still depends on the passing situation and the staff's usual preference. [NFL study and both seasons](https://github.com/MPags02/sunday-personnel/tree/baace32d213118993f010226864a18af82f22ce4/Tools/Experiments/TwoReceivingTightEnds)

## Replaying a season

Compile the Swift observer against this branch's testing-enabled PersonnelCore. Pass the seed, a private empty save directory and the destination JSON path.

```sh
./opposing-tight-ends 76214 /tmp/te-76214 season-76214.json
```

At the start of every week the observer plays each fixture twice with the same available players, coaches and random seed. One defense uses the previously recorded receiving work on each side. The comparison has the same coaches and players with this piece of opponent information removed. It then advances the ordinary career so next week's staff sees injuries and actual completed games. Two save-and-reopen checkpoints verify that the prior work persists.

Counts show base, nickel and dime personnel against each type of tight-end pair, along with targets, catches and which defender covered each first read. A matched substitution example requires identical prior events, offensive lineup, clock, yard line and down and distance. Only the first difference in a replay qualifies for this check.

## Matched games

Across 544 paired fixtures, 155 first differences changed base to nickel and 81 changed nickel to base while the entire previous game history was still identical. In Week 3 Flint Hills sent José Gao onto the field and Griffin Dixon off against Clifton Hawkins and Victor Cooper. On third and ten, Cooper was the first read, Jabari Bryant covered him and the pass fell incomplete. Gao's entry changed the personnel. The pass coverage credit belongs to Bryant.

With two previously frequent targets, five or more defensive backs appeared on 55.2% versus 48.2% of plays in one league and 47.1% versus 40.6% in the other. On poorly sampled pairs, the staff kept its default. Following the first substitution the two games can develop differently, so the full-season totals include different later score, clock and injury situations. [First league](season-76214.json) · [Second league](season-80856.json)

A second tabulation applies the raw NFL thresholds with 40 unweighted previous dropbacks per tight end. In comparable sets, at least one rarely targeted tight end appeared on 343 of 9,674 eligible plays in the first league and 596 of 6,144 in the second. In the NFL sample those counts were 1,175 of 3,428 in 2023 and 1,110 of 4,077 in 2024. Most fictional pairs showed substantially more receiving usage. The defensive response alone cannot supply the variety missing from the offensive roles.
