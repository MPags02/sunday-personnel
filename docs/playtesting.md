# Playtesting the football simulation

Start with the [open issues](https://github.com/MPags02/sunday-personnel/issues). Each finding records the observed behavior, the build or sample where available, and how to check it. An issue stays open while its candidate is being tested. The commit linked when an issue closes identifies the fix that reached the game.

## Where the simulation needs work

| Area | Findings to reproduce |
| --- | --- |
| Quarterback careers and club decisions | [Productive quarterbacks receiving no bids](https://github.com/MPags02/sunday-personnel/issues/1), [day-two rookie QB workload](https://github.com/MPags02/sunday-personnel/issues/15), [budget for two starters](https://github.com/MPags02/sunday-personnel/issues/7), [prices after a season without work](https://github.com/MPags02/sunday-personnel/issues/36), [renegotiating an existing franchise tag](https://github.com/MPags02/sunday-personnel/issues/42) |
| Careers and scouting | [RB second contracts](https://github.com/MPags02/sunday-personnel/issues/9), [WR opportunity after his rookie deal](https://github.com/MPags02/sunday-personnel/issues/10), [aging reserve backs](https://github.com/MPags02/sunday-personnel/issues/13), [time between clubs and retirement](https://github.com/MPags02/sunday-personnel/issues/5), [scouting reports and pins after a move](https://github.com/MPags02/sunday-personnel/issues/17) |
| Quarterback and protection | [Extreme sack seasons](https://github.com/MPags02/sunday-personnel/issues/2), [sack yardage](https://github.com/MPags02/sunday-personnel/issues/4), [chip and release](https://github.com/MPags02/sunday-personnel/issues/3), [opposite-edge pressure](https://github.com/MPags02/sunday-personnel/issues/20), [pocket movement](https://github.com/MPags02/sunday-personnel/issues/26), [hot reads](https://github.com/MPags02/sunday-personnel/issues/28) |
| Personnel and offensive outcomes | [Defensive front rotation](https://github.com/MPags02/sunday-personnel/issues/18), [pass-rusher alignment](https://github.com/MPags02/sunday-personnel/issues/21), [intermediate passing depth](https://github.com/MPags02/sunday-personnel/issues/24), [running back workload and yardage](https://github.com/MPags02/sunday-personnel/issues/29), [two-TE run check](https://github.com/MPags02/sunday-personnel/issues/31), [how often second down leaves one yard](https://github.com/MPags02/sunday-personnel/issues/32), [red-zone route choices](https://github.com/MPags02/sunday-personnel/issues/37), [end-zone coverage](https://github.com/MPags02/sunday-personnel/issues/38) |
| Defense and player records | [Assists after a catch](https://github.com/MPags02/sunday-personnel/issues/8), [first tackle on a screen](https://github.com/MPags02/sunday-personnel/issues/33), [late help on a screen](https://github.com/MPags02/sunday-personnel/issues/11), [deep pursuit](https://github.com/MPags02/sunday-personnel/issues/12), [two tacklers arriving together](https://github.com/MPags02/sunday-personnel/issues/14), [open-field pursuit on screens](https://github.com/MPags02/sunday-personnel/issues/39) |
| Fumbles and possession | [Fumbles after catches, sacks and scrambles](https://github.com/MPags02/sunday-personnel/issues/34), [recovery by either team](https://github.com/MPags02/sunday-personnel/issues/35) |
| Special teams | [Fair catches](https://github.com/MPags02/sunday-personnel/issues/22), [return pursuit](https://github.com/MPags02/sunday-personnel/issues/23), [full-season punt volume](https://github.com/MPags02/sunday-personnel/issues/25), [final-snap kicks](https://github.com/MPags02/sunday-personnel/issues/27) |

## What has reached the game

| Shipped change | Evidence in the repository |
| --- | --- |
| Running back cards distinguish a coach’s assignment from the scout’s read. Promoting Aaron Tran gave him 104 carries across six weeks versus 64 with Hayden Foster starting. Both versions of the depth chart kept the same opening protection plan. | [Finding and paired games](https://github.com/MPags02/sunday-personnel/issues/40) · [Scouting change](https://github.com/MPags02/sunday-personnel/commit/364885e) |
| Windows player cards show production when a player gets a carry or target. A catch for zero yards, a rush for a loss and a special-teams-only assignment survive reopening the career. | [Finding and historical cases](https://github.com/MPags02/sunday-personnel/issues/41) · [Player cards and offseason regression](https://github.com/MPags02/sunday-personnel/commit/bddc342) |
| Running backs rotate by series. Each offensive lineman records his pass-blocking snaps. A defender can end a breakaway at the sideline. | [Engine and regression tests](https://github.com/MPags02/sunday-personnel/commit/9529ce9) |
| Clubs reserve cap room for settled draft picks and price veteran receivers and corners. Coaches consider longer field goals. | [Market, kicking and tests](https://github.com/MPags02/sunday-personnel/commit/cca83bd) |
| A safety can take over a downfield route. The defender who reaches the pass earns coverage credit. Runs can have a primary tackler and a helper. | [Safety assignments](https://github.com/MPags02/sunday-personnel/commit/052afa1) · [Contact at the catch point](https://github.com/MPags02/sunday-personnel/commit/9c4444f) · [Run tackle credit](https://github.com/MPags02/sunday-personnel/commit/b15f36e) |
| A catch two yards deep in the end zone from the five records seven air yards and five official yards. Older film displays a lower bound when the original play only stored depth to the goal line. | [Playtests and legacy saves](https://github.com/MPags02/sunday-personnel/issues/30) · [Shipped game and film change](https://github.com/MPags02/sunday-personnel/commit/d429b98) |
| Short-field punts account for the target, flight and coverage. Players compare affordable competing contracts. Two reopened spring auctions changed the club and guaranteed pay for Cole Scott and Tomas McBride. | [Punt placement](https://github.com/MPags02/sunday-personnel/issues/19) · [Competing offers](https://github.com/MPags02/sunday-personnel/issues/6) · [Shipped changes](https://github.com/MPags02/sunday-personnel/commit/c29504b) |
| Weekly defensive game logs show the tackles a player recorded. Easton Bradford recorded three tackles in Week 11, one with help, and 19 that season. Both totals survived a save and reopen. | [Original finding and verification](https://github.com/MPags02/sunday-personnel/issues/16) · [Shipped fix and regression](https://github.com/MPags02/sunday-personnel/commit/19b1a7f) |
| Both clubs keep their playoff gamebooks and individual postseason totals. A player card shows protection and tackle totals for the selected season. | [Postseason accounting](https://github.com/MPags02/sunday-personnel/commit/17a9210) · [Selected-season card](https://github.com/MPags02/sunday-personnel/commit/89a7087) |
| The audit follows receivers and runners through each quarter, and follows drafted passers and backs into their next contract. | [Quarter-by-quarter checks](https://github.com/MPags02/sunday-personnel/commit/89e0f54) · [Quarterback careers](https://github.com/MPags02/sunday-personnel/commit/61f337e) · [Running back careers](https://github.com/MPags02/sunday-personnel/commit/08bca1a) |

Each candidate linked from an issue can be reviewed on its own branch. Earlier experiments, including superseded versions, are preserved as original patches with SHA-256 digests. [Candidate branches](https://github.com/MPags02/sunday-personnel/branches/all) · [Historical patch manifest](https://github.com/MPags02/sunday-personnel/blob/playtest/source-history/experiments/manifest.tsv)

## Run a check

For a fast check of the installed Windows engine, run this from the repository root. Replace the executable path with the one in your extracted Windows package. The audit creates a separate career in a temporary directory.

```powershell
python Tools/audit_simulation.py --engine "C:/path/to/SundayPersonnel/engine/PersonnelEngine.exe" --seed 84217 --seasons 2 --play-by-play
```

For a career study, use `--seasons 25`. Add `--keep-careers "C:/path/to/new-audit-folder"` to keep the resulting save. To check an already exported career, run `python Tools/audit_simulation.py "C:/path/to/exported.career"`. The JSON report distinguishes league-wide weekly records from the 17 featured regular-season gamebooks per season. See the [simulation testing notes](development.md#testing-the-football-simulation) for other checks and NFL comparisons.

For a real-world comparison, the following command downloads public NFL regular-season statistics and draft records. It prints each drafted quarterback's fourth-year passing yards and his attempts in years five and six. Use `--cache <directory>` to reuse downloads.

```sh
python Tools/compare_nfl_quarterback_careers.py
```

In the original 25-season game run, 30 of 39 qualifying passers had no attempts in either following season. Among NFL quarterbacks drafted in 1999–2020, 16 reached 4,000 yards in year four. One missed year five and returned in year six. All 16 attempted a pass in the two-year window. Use the same draft-year definition and regular-season window when retesting a changed engine. [Employment investigation](https://github.com/MPags02/sunday-personnel/issues/1) · [NFL draft data](https://nflreadr.nflverse.com/reference/load_draft_picks.html) · [NFL season data](https://nflreadr.nflverse.com/reference/load_player_stats.html)

For sack yardage, the same play-by-play audit reports each passer’s yards lost by quarter and the distribution of individual losses in the featured games for each season. Run `python Tools/compare_nfl_sack_losses.py` to compare against five NFL regular seasons. Use `--data-dir` with downloaded nflverse play-by-play files for offline use. Both comparisons include zero-yard sacks and use official yardage at the goal line. The NFL reference excludes fumbles, penalties and two-point attempts. [Sack investigation](https://github.com/MPags02/sunday-personnel/issues/4) · [Reference play-by-play](https://nflreadr.nflverse.com/reference/load_pbp.html)

The featured-game audit also counts catches, sacks, scrambles and designed runs, including fumbles and recoveries on each. Earlier gamebooks record a lost rushing fumble without naming who forced it. Run `python Tools/compare_nfl_contact_fumbles.py` to see equivalent opportunities and first fumbles by the original ball carrier in five NFL regular seasons. Use `--data-dir` for local play-by-play files. Unknown recovering teams remain a separate count. The NFL comparison excludes penalties, laterals, kneels and conversion attempts. [Contact fumbles](https://github.com/MPags02/sunday-personnel/issues/34) · [Loose-ball recovery](https://github.com/MPags02/sunday-personnel/issues/35)

When a playtest finds another defect, open or update its issue with the seed, build, observed outcome and a repeatable check. Push the candidate source when available. Link the merged commit and the result of a regression check through the playable game before closing the issue.
