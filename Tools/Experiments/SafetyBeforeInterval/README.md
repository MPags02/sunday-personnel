# A safety on the final down of a period

The prior regression looked up four schedule IDs whose older games ended a quarter on a safety. On public 18f146a none of those games had the event. A replay of actual new gamebooks found both required restarts. [Two ordinary gamebooks](ordinary-games.json)

| Game | Final down | First play of next period |
| --- | --- | --- |
| 774992, fixture 195, Bayou Port at Granite Coast | Laurence Owusu sacked Fernando Andrade from the 4 for a safety at Q2 0:00. Bayou Port won 20–17. | Tariq Holland's regular second-half kickoff put Bayou Port at its 35. |
| 60763, fixture 107, Columbia at Tidewater | Jeremy Archer sacked Julian Bellamy from the 4 for a safety at Q3 0:00. Tidewater won 19–3. | Columbia's free kick opened Q4 at 15:00. Drew Little returned it 29 yards for Tidewater. |

NFL rules distinguish the second-half kickoff and the free kick after a safety. These two ordinary sacks have no penalty extending the half. [NFL rulebook, Rules 4, 6 and 11](https://operations.nfl.com/rules-officiating/2026-nfl-rulebook)

The native regression starts a third-and-12 with the home offense at its own 1 and one second remaining. The quarterback, blockers and defense resolve the down. On an actual sack safety the test checks the two points, scoring time, goal line and both restarts. Q2 must produce the correct recipient under both possible opening coin tosses. The fourth-quarter checkpoint used by the other clock tests delegates to the same state initialization.

The public observer plays entire games. Build it against the release PersonnelCore library and pass the two original universe seeds.

```sh
swift build -c release
PRODUCTS=$(swift build -c release --show-bin-path)
swiftc -O -I "$PRODUCTS/Modules" Tools/Experiments/SafetyBeforeInterval/main.swift "$PRODUCTS"/PersonnelCore.build/*.o -o safety-interval
./safety-interval 774992 60763
swift test -c release --filter SafetyKickAtQuarterTests
```
