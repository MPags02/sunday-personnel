# Defensive depth and interception opportunities

Using seed 51272, I took Fox River's pressure-man job and replayed the season with Felix Smith promoted from CB2 to CB1 ahead of Victor Collins. Both are outside corners. Smith has better hands, Collins has better matching technique, and the GM's only tactical action was a place on the depth chart. I repeated the same experiment at Silver Basin in a split-safety system with Gregory Fisher and Jacob Coleman. These are four related 272-game league paths; their games cannot be treated as independent observations.

| Club | Corner | Original INT / breakups | Promoted INT / breakups | Team picks | Opponent passing yards |
| --- | --- | --- | --- | --- | --- |
| Fox River | Felix Smith | 1 / 1 on 576 total snaps | 5 / 8 on 1,082 | 15 → 15 | 3,516 → 3,468 |
| Silver Basin | Gregory Fisher | 5 / 3 on 1,076 total snaps | 1 / 0 on 1,051 | 15 → 16 | 4,345 → 4,432 |

In Fox River's 30–3 Week 18 win over Lake City's spread vertical offense, Smith returned interceptions 42 yards for a touchdown and 11 yards to the opponent's 34. The opponent threw for 109 yards. His regular-season card identified 114 of 203 first-read windows open, 88 of 138 first-read targets caught and five takeaways. His new position changed the assignment volume. Split-safety workloads moved differently, and these two outcomes alone cannot identify the cause of the interceptions.

The released core replay changed only the assigned defender's hands from 45 to 90 on each actual throw, retaining the original QB read, pressure, target and air yards. Different arriving helpers, brackets and screens were excluded. On 12,940 throws from 272 full fixtures, 114 breakup contact labels changed but no pass changed outcome. Both arms produced 236 first-read interceptions, 50 second-read interceptions and 48 outlet interceptions. An existing independent arriving-safety mechanism on otherwise completed balls remains outside this sample. The matched-throw comparison is in main.swift and the 17-game GM replay is in season.py.

Across the four league paths, 469–496 passes were intercepted and 784–837 passes were broken up. The 2021–25 NFL play-by-play files give 380–440 interceptions and 1,762–1,874 distinct non-intercepted passes with a credited pass defender per regular season. Those event definitions distinguish an interception from another defender playing the ball. A tracking nearest defender can differ from the original assignment. The NFL scouting comparison describes mirroring a route and securing an interception as different skills. [NFL evaluator's ball-skill study](https://www.nfl.com/news/which-top-cb-prospects-are-stickiest-in-coverage-0ap3000000517157) · [NFL 2024 interception totals](https://www.nfl.com/stats/team-stats/defense/interceptions/2024/reg/all) · [Play-by-play source](https://github.com/nflverse/nflverse-data/releases/tag/pbp)

```text
python season.py ENGINE NEW_FOX_DIRECTORY fox.json --club 3
python season.py ENGINE NEW_PROMOTED_DIRECTORY promoted.json --club 3 --promote
python season.py ENGINE NEW_SILVER_DIRECTORY silver.json --club 13
python season.py ENGINE NEW_SILVER_PROMOTED_DIRECTORY silver-promoted.json --club 13 --promote
python nfl.py NFLVERSE_PBP_AND_ROSTER_DIR nfl.json
```

Compile main.swift against a testing-enabled release PersonnelCore library and module. Supply an optional numeric offset to replay another 272 fixtures. The recorded files give the named player and unit outcomes, individual season highs, position totals and every week's opponent. [Simulation finding](https://github.com/MPags02/sunday-personnel/issues/125) · [Film finding](https://github.com/MPags02/sunday-personnel/issues/124)
