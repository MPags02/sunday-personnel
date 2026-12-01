# Who intercepted the pass and who reached the runner?

Six released 272-game calendars yielded 2,397 interceptions secured in the field. The cornerbacks had 1,469, the safeties 570 and the linebackers 358. No tackle or edge recorded one. Among 1,680 NFL field picks, 36 belonged to defensive ends, 25 to tackles and five to nose tackles. These groups exclude all players listed as outside linebackers. In the passer's own territory, the identity and location of the player who can first touch the ball change who is available to pursue.

Cam Heyward deflected and secured Justin Fields' pass at the line. A.J. Epenesa likewise tipped and caught a Patrick Mahomes pass. Aidan Hutchinson's 20-yard return against the Giants came from dropping into coverage. Those plays require different assignments, ball paths and realistic recovery chances. The five-season NFL field data include just five TDs on 48 negative-air-yard picks by DE/DT/NT. [Steelers film](https://www.steelers.com/video/highlight-heyward-locks-down-interception) · [Buffalo game report](https://www.buffalobills.com/news/bills-20-chiefs-17-final-score-game-highlights-stats-to-know) · [NFL game analysis](https://www.nfl.com/news/2022-nfl-season-week-11-what-we-learned-from-sunday-s-games)

## Contact after an interception

The held field-return pursuit model allows the runner to maintain full acceleration when a real reachable opponent misses. A separate first-contact comparison looked at carrier speed three frames before and three frames after charted contact. It used the NFL/PFF 2022 Weeks 1–9 tackle sample, a moving carrier at 3.5 or more yards per second, no accepted foul, and a named nearest defender within 1.5 yards with a missed tackle and no eventual tackle or assist. These were ordinary scrimmage carriers. The tracking collection contains no sample of tracked interceptions. [NFL data definitions](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data?select=players.csv) · [NFL tracking system](https://operations.nfl.com/game-operations-logistics/technology/performance-tracking-data-next-gen-stats)

Across 1,002 such plays, the median after/before speed ratio was 0.900, with an interquartile range of 0.784–0.997. Restricting to 845 isolated contacts with exactly one nearby defender gave 0.907 (0.797–1.006). In the experimental patch, a failed reach can cost speed in proportion to how narrowly the runner escaped the attempted wrap. Other pursuers continue moving while he regains speed.

| Fixed original catches | Previous experiment | With the missed-wrap speed cost |
| --- | ---: | ---: |
| Development scores, 1,297 throws | 211 | 202 |
| Held-out scores, 1,100 throws | 208 | 202 |
| LB scores on catches behind the line, 111 throws | 57 | 57 |
| Non-scoring 14–19 yard gains | 189 | 195 |
| Zero-yard returns | 701 | 701 |

The experiment makes only a small difference to the excess scores and leaves the behind-line problem intact. The tracking is a comparison for the physical response after a missed tackle; it cannot establish the locations of offensive linemen or velocities of linebackers at a real interception.

Run `python first_contact.py <folder-of-2024-tackling-parquet-files>` with DuckDB installed. To replay the six game samples, apply `physical-first-miss.patch` to field-candidate commit `6192741` and use the parent folder's `build-observer.ps1 -Observer field` against the original public core. The public runtime and the end-zone-only candidate stay separately reproducible.
