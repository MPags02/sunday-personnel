# In-season cap room for unsigned veterans

The audit takes a snapshot before each of the 18 regular-season weeks and then lets the career advance normally. Each snapshot records every club's roster count, cap, committed payroll and cash room. The first appointment starts after a simulated prior season and offseason, so the league has an actual veteran market. The selected GM makes no offers. The rival count therefore covers the 31 clubs with automated signings. [Issue #319](https://github.com/MPags02/sunday-personnel/issues/319)

The candidate pool includes healthy unsigned players aged 25 or older with at least 200 recorded snaps in the prior season. Kickers and punters use a 30-snap cutoff. For each rival and veteran, the observer searches for the least expensive fully guaranteed one-year offer the agent would accept in that role. It converts that offer to the week's payable salary and compares it with position-specific signing room. Full rosters can have enough room for the salary. The observer separately checks whether an open slot exists and whether a legal same-position reserve release would make the signing affordable, using the released player's guarantee and the agent's new role forecast. It also tracks where even the prorated league minimum exceeds all rivals' position-specific room.

Recorded signings come from the career's actual transactions after advancing the week. Affordability describes the opening snapshot. Waivers, trades, agent choices, the timing of upgrade reviews and cross-position roster moves can all affect the result during that week. The same-position release calculation covers the club's chosen expendable reserve. The game also considers certain cross-position cuts during upgrade reviews. Existing conditional releases already include remaining guaranteed salary. The separate #274 branch adds contract restructures after #271. The NFL's veteran salary benefit applies to qualifying one-year deals for players with at least four credited seasons. Its cap charge uses the two-season minimum, so it is a targeted benefit tied to the league's service-based pay floor. [NFL Football Operations](https://operations.nfl.com/calendar-events/nfl-free-agency/contract-language#veteran-salary-benefit)

## Reproduce

Use the b113 release tree for the baseline. In advance of the release, `a4c78831` is the local projection carrying both the declining asks and the retirement rule. Record the exact revision of the engine before comparing the same seeds on the landed tree. The audit runs headless through Swift Package Manager.

```sh
study=$PWD/Tools/Experiments/InSeasonCapRoom
engine=/absolute/path/to/engine-checkout
scratch=/absolute/path/to/study-build
swift build --package-path "$engine" -c release --target PersonnelCore \
    --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build --package-path "$engine" -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$bin/Modules" "$study/main.swift" "$bin"/PersonnelCore.build/*.swift.o \
    -o "$scratch/in-season-cap-room"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/in-season-cap-room" 31901 31902 31903 > "$scratch/weeks.jsonl"
python3 "$study/summarize.py" "$(git -C "$engine" rev-parse HEAD)" "$scratch/weeks.jsonl" results.json
```

When linking against a source revision that includes #271, pass `-D ADJUSTED_CAP` to `swiftc` so the club payroll rows use the rollover-adjusted cap.
