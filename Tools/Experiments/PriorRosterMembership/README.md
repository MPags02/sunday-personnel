# Prior-season roster familiarity

An observer knows an athlete's prior active or injured-reserve membership through the public Career.wasOnRosterLastSeason query. The club keeps the players who leave during the season and adds the active and injured lists at the final. The year dates this record through retention, spring bids, camp and the following season. A new employer only receives credit for the season in which the athlete actually joined its active roster.

In the Channel Bay career, the GM cut reserve quarterback Benjamin Williams before the opener, signed kicker Julian Garza to the practice squad, and subsequently placed edge rusher Matthew Barrett on injured reserve. Channel Bay still had spring rights to Garza. The archived roster recognized Williams and Barrett and kept Garza off its prior active roster. Wide receiver André Malone's contract expired. Channel Bay knew him while its bid was outstanding, and Cypress City's spring signing gave it no prior-season familiarity with him. The same answers held after reopening the following camp’s completed roster. [Source issue](https://github.com/MPags02/sunday-personnel/issues/57)

The study independently observed 1,766 club/player pairs during 22 weekly advances, including 85 with zero regular-season snaps and 29 players seen on multiple clubs. The other ten of 1,776 filed memberships came from the five completed Week 1 trades the GM inherited. The original league transactions identify each player and club. The public helper was checked after reopening five checkpoints. The older 2032 free-agent market was checked against the original 272 regular-season game lineups, including both clubs for Isaiah Morris and a practice-only year for Cedric Freeman. Older uncharted zero-snap stints may be unknowable. Current contracts, rights, tags, bids, and undifferentiated practice attendance cannot establish a former active job by themselves. [Observed results](../../../docs/playtests/prior-roster-free-agents.json)

```text
python season.py PersonnelEngine.exe EMPTY_DIRECTORY
python legacy.py OLD_SPRING_SAVE.career OLD_OBSERVATIONS.json
```

To check the public method directly, compile main.swift against the matching PersonnelCore module/library and pass it the new career directory. A second argument checks a historical save directory against the generated observations. For example, this is the Windows Swift package layout after the native build.

```powershell
$module = Get-ChildItem .build/out/Intermediates.noindex -Recurse -File -Filter PersonnelCore.swiftmodule | Select-Object -First 1
$lib = Get-ChildItem .build/out/Products -Recurse -File -Filter PersonnelCore.lib | Select-Object -First 1
swiftc -O -I $module.DirectoryName Tools/Experiments/PriorRosterMembership/main.swift $lib.FullName -o roster-proof.exe
./roster-proof.exe EMPTY_DIRECTORY
./roster-proof.exe OLD_SAVE_DIRECTORY OLD_OBSERVATIONS.json
```
