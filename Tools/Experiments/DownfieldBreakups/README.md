# Who can break up a deep ball after recovering in coverage?

Four independently generated opening leagues, 272 complete regular-season fixtures apiece, were replayed on the football source used by `d520db8` and `e3d1bcd`. The observer follows unbracketed WR and TE targets at 6+ air yards short of the goal line. It excludes screens, passes with an unknown target or assignment, and calls that never produced a targeted pass. The release's formation and QB logic choose the eligible receiver, defensive assignment, throw and timing on every snap.

| Nearest charted defender on 20+ air-yard throws | Targets | Had space on the QB's read | Breakups on those open reads | Other incompletions on those open reads, excluding recorded drops |
| --- | ---: | ---: | ---: | ---: |
| Assigned marker arrived | 1,766 | 1,192 | 0 | 721 |
| Another defender arrived | 270 | 266 | 31 | 155 |
| No defender recorded within reach | 2,565 | 2,522 | 0 | 1,461 |

When the assigned marker arrived, 67 passes were broken up across all reads. All 67 came on reads that were already closed. On the released model, a recovered primary defender can accompany an initially open receiver to the catch point but cannot break up that unbracketed pass. A separate arriving helper has a legal ball-contact path there. The 721 uncredited misses could include genuine misses wide of both men. These files contain no tracking evidence that all 721 should become breakups.

The NFL comparison on the larger, less restricted set is 1,378 credited non-interception breakups on 8,845 throws of 20+ air yards in the field of play (15.6%). The comparable simulation sample had 281/9,646 (2.9%). The play-by-play supplies the credited defender, but does not by itself establish each original assignment or whether the QB saw the target open. [Depth comparison and its definitions](https://github.com/MPags02/sunday-personnel/issues/128) · [NFL Next Gen Stats on defender assignment and ball-path leverage](https://www.nfl.com/news/next-gen-stats-new-advanced-metrics-you-need-to-know-for-the-2025-nfl-season)

Compile `main.swift` against a testing-enabled optimized `PersonnelCore`. Run the resulting executable once with each roster seed in `defenders-by-roster.json`: 39067, 51272, 61821 and 72673. Each prints its table by target depth and arrival. For the 20+ band the four rosters recorded 20/1,361, 32/912, 29/1,102 and 25/1,226 breakups, respectively.
