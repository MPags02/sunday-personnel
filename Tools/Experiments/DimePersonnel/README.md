# Who earns the sixth defensive back's assignment?

A coach can replace the second linebacker in a four-man front with an available safety or corner. His first job is the attached inside receiver. The other inside defender keeps his own assignment. If the offense runs, the sixth back has to reach the ball from his wider alignment. The GM sets the depth chart. The coach chooses the package.

Across two opening-roster schedules (544 games), the extra player took 5,356 regulation scrimmage snaps. A safety took 2,556 and a corner 2,800. Kenneth Little covered the first read 16 times, faced 12 throws on that assignment, blitzed 11 times and made first contact on nine runs. All 10,880 defensive-back game lines in each version matched their special-teams-adjusted box scores, including position snaps on conversions. [Schedule results and every player](regular-season-comparison.json)

In the 2022–24 NFL regular seasons, six defensive backs faced three receivers on 3,684 of 8,793 third or fourth downs with seven or more yards to go (41.9%). Here the two game leagues reached 31.3% and 29.9%. Some real six-back defenses replace a lineman. This version always replaces a linebacker and retains the four-man front. For the comparison, the NFL sample uses exact listed 11 and 12 personnel. The game's second offensive bin includes emergency replacements with fewer than three listed wide receivers. [NFL analysis and participation sources](https://github.com/MPags02/sunday-personnel/tree/c3cb033f7af7b9815b0b7afb57aeccea2a1165e3/Tools/Experiments/DefensiveAssignments)

To replay either league, compile the core Swift sources with the observer, then pass the opening league seed and result path. Run the observer on the control revision recorded in the JSON for the paired comparison. Each arm uses the same fixture seeds and weekly plans. The snap audit excludes kicking plays and reconciles scrimmage tries separately. The package breakdown uses regulation scrimmage plays and excludes spikes and kneels.

```sh
swiftc -O -whole-module-optimization $(find Sources/PersonnelCore -name '*.swift') Tools/Experiments/DimePersonnel/main.swift -o /tmp/dime-study
/tmp/dime-study 76214 /tmp/dime-76214.json
/tmp/dime-study 80856 /tmp/dime-80856.json
```
