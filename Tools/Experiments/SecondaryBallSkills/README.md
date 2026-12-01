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

## Reached interception trial

In trial `ddd5249` an assigned defender who reaches an off-target ball can secure it or knock it away. With identical throws, changing the defender's catching skill from 45 to 90 produced 2,534 and 2,746 interceptions on 105,149 throws. The released engine gave both defenders 2,608 interceptions in 105,073 throws. All quarterback read, pressure-time, release-time and depth comparisons within each engine passed. Across two calendars, 2,439 full matchup/ball-seed pairs with a named arriving defender were identical between builds. Sixteen passes went from incomplete to intercepted and one went the other way. All 952 receiver catches in those pairs remained catches.

The trial raised natural league interceptions from 3,548 on 150,916 attempts to 3,644 on 150,992 attempts over 2,176 games. Each calendar had more interceptions. This first model remains experimental. On 212 identical eligible plays in two designated calibration calendars the real defenders' average hands rating was 75.1. With their actual ratings, the first model yielded 170 picks compared with the original 155. Moving the neutral point from a 65-handed defender at one yard to a 75-handed defender at 0.6 yards yielded 155 on the same plays. These are simulator calibration choices. The other six calendars are held aside for evaluation.

The `throwDepth.fieldDepth` table excludes end-zone targets on both sides. On released 20-plus-yard throws aimed short of the goal line, 281 of 9,646 had a credited non-interception breakup (2.9%). Across the five NFL seasons, 1,378 of 8,845 did (15.6%). Completion rates were 31.9% and 38.4%. The pass-breakup difference remains with plenty of incompletions to inspect. Mere proximity to a receiver provides insufficient evidence to assign a breakup. [NFL Next Gen Stats on defender assignment and ball-path leverage](https://www.nfl.com/news/next-gen-stats-new-advanced-metrics-you-need-to-know-for-the-2025-nfl-season)

To reproduce `matched-calendars.json`, supply original and candidate observer output at each offset in `compare.py`. Use the names `calendar-{original,candidate}-OFFSET.json`. For offsets 0 and 51499 pass `exact-{original,candidate}-OFFSET.json` as the observer’s second argument to save matchup hashes. Also build the trial observer with `-D SECURE_SWEEP` and pass `sweep-OFFSET.json`. This records the same reached opportunities with just the assigned marker's hands shifted in six steps. The unmodified core observer supplies `field-depth-OFFSET.json`. `nfl.py` supplies `nfl-field-depth.json`. Run `season.py` under each package to write `club-CLUB-ROLE.json` and `candidate-CLUB-ROLE.json` for clubs 3 and 13, with roles `control` and `promoted`.

```text
python compare.py RESULTS_DIRECTORY matched-calendars.json
```

## Calibrated trial and reopened game film

In the six held-out calendars, interceptions went from 2,617 in the release to 2,623. The first trial had 2,697. Over all eight calendars the calibrated trial recorded 3,556 interceptions on 150,997 official attempts (release 3,548/150,916), 6,764 other broken passes (6,465), and 78,129 points (78,027). Those 299 additional credited breakups still leave a substantial league-level shortfall. The separate depth study is in issue #128.

On 105,138 throws replayed within the calibrated engine, the 45-hands defender intercepted 2,434 and the 90-hands defender intercepted 2,679. Both variants allowed the exact same 67,856 receiver catches. In the two calibration calendars, 2,449 separately identified full matchups and ball seeds could also be paired between the release and final trial. Seven incomplete passes became interceptions, seven interceptions became incompletions, and all 955 completed balls remained catches. A change to a possession can alter subsequent game states, so the remaining throws on the two builds cannot be paired this way.

Four normal Windows seasons reconciled every club's interceptions with its opponents' quarterback lines and reopened the selected player's final card. Felix Smith in the promoted Fox River career knocked down Seth Mercer's 24-yard target with 9:25 left in the fourth at Bayou Port and secured Jeremiah Khan's 42-yard target with 8:34 left in the second at Gulf Landing. Both appear in selected-snap details and count for their correct defender. A 149-play game from the release contained two recorded interceptions and no retroactively assigned interception chances. Eight selected native tests of ball skills, catcher attribution and bracket assignments passed. The production delta uses one optional event field. The same shared film fact is consumed by both clients. These runs used the packaged Windows engine, and no Apple device build was exercised.

```text
python compare.py RESULTS_DIRECTORY matched-calendars.json --arms candidate secure
python film.py CALIBRATED_ENGINE NEW_DIRECTORY film.json --legacy RELEASED_FOX_FINALE.career
```
