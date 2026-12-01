# Hiring the next coordinator after a promotion

In three careers on `50ee53d`, over 13 complete seasons, rivals made 72 head appointments and 36 coordinator appointments. All 36 coordinators replaced somebody promoted to head coach. The replacement transaction always takes the cheapest available coach in the departing role. [Open vacancy](https://github.com/MPags02/sunday-personnel/issues/160) · [Voluntary retention and changes](https://github.com/MPags02/sunday-personnel/issues/133)

The numbers below compare two real candidates the team could fund immediately before the first one accepted. All trials use their actual role and game-day instructions through the next 17 matchups. Each fixture receives 32 matching draws per candidate. The cheaper hire was the one in the saved career. The alternative kept the prior scheme.

| Seed, spring after season and club | Actual hire | Affordable alternate | Alternate margin/game | 95% fixture interval |
| --- | --- | --- | ---: | ---: |
| 84217, 2026 Piedmont | Keane Robinson | Sean Evans | +1.43 | +0.58 to +2.22 |
| 51671, 2026 Fox River | Ellis Berry | Marcel Barrett | −0.23 | −2.17 to +1.56 |
| 84217, 2027 Bayou Port | Abel Martin | Gregory Liu | −0.21 | −0.93 to +0.57 |
| 84217, 2027 Big Bend | Ellis Bates | Cecil Barker | −0.41 | −1.81 to +0.92 |
| 72843, 2030 Piedmont | Aaron Cameron | Sebastian Malone | +2.34 | +1.27 to +3.46 |
| 72843, 2030 Lake City | Sebastian Malone | Grant Graham | −1.02 | −1.84 to −0.20 |

Malone was available for the first of the two 2030 jobs, then took the second. Both improvements cannot be purchased at once. Positive changes in passing yards or an individual defender's coverage also do not alone identify the better team.

## Replay

Use the same game revision for the Windows engine and testable Swift module. Run three or five seasons in new folders. Copy the actual retention checkpoint into a fresh season. For example:

```text
python -B Tools/Experiments/StaffReplacement/collect_reviews.py PersonnelEngine.exe 84217 3 seed84217
python -B Tools/Experiments/StaffReplacement/finish_spring.py PersonnelEngine.exe seed84217/2026-retention/<saved-id>.career opening84217
swiftc -O -I <PersonnelCore-module-directory> Tools/Experiments/StaffReplacement/main.swift <PersonnelCore.lib> -o paired-coaches.exe
paired-coaches.exe seed84217/2026-review opening84217 25 232 32 piedmont.json
python -B Tools/Experiments/StaffReplacement/summarize.py piedmont.json
```

The seed/year/club/alternate identifiers in table order are `84217/2026/25/232`, `51671/2026/3/232`, `84217/2027/8/233`, `84217/2027/22/231`, `72843/2030/25/233`, and `72843/2030/0/257`. The 51671 and 72843 audit careers used five seasons each.

Each week first applies ordinary waivers, practice recruitment, roster work, trade review and funded free-agent signings. Both game variants share the resulting rosters, injuries, field and familiarity. Each staff still prepares its own plan against the opposing club. The alternate gets no familiarity bonus. The real career advances independently, producing the next week's actual rosters. Four comparisons had separately retained next-season finish files; all 68 corresponding team scores and opponent scores matched those files. The two 2031 season comparisons began at the final archived spring, with no independent season-end file for that career.

The per-fixture reports retain score, passing, rushing and two returning players at the affected unit. The player study selects the prior season's highest-snap returning QB and WR for an offensive hire, or edge and corner for a defensive hire. The bootstrap resamples fixtures as clusters. Its interval describes this team's schedule and the sampled draws.
