# Quarterbacks escaping pressure over four seasons

Three signed Windows careers followed Eric Hart (Big Bend, seed 72251), Edgar Powell (Laurel City, 46351) and Zachary Chang (Cascade Ridge, 29426) from 2026 through 2029. The GM set the featured quarterback first on his own depth chart and otherwise advanced normally. Each of the 12 seasons reopened at review. The 204 featured gamebooks include both offenses. The season ledger also follows players who worked for a new club. Their opening club and recorded game employers are listed separately. [Individual seasons and gamebook counts](public-careers.json)

| Passer | 2026 speed | 2029 speed | Scrambles across the four seasons | Sacks across the four seasons |
| --- | ---: | ---: | --- | --- |
| Eric Hart | 95 | 91.16 | 43, 47, 32, 0 | 46, 44, 37, 0 |
| Edgar Powell | 94 | 94.74 | 6, 50, 46, 37 | 2, 29, 24, 25 |
| Zachary Chang | 69 | 64.42 | 16, 9, 16, 0 | 26, 26, 46, 0 |

Hart rushed for 392 yards on 43 scrambles and 520 more on 90 designed keeps in 2026. His 2028 scrambles still gained 351 yards on 32 attempts, but he had only 415 official pass attempts that season. In 2029 he opened the season unsigned and recorded zero snaps. A career’s sack total reflects opportunity, teammates, and opponents as well as the player’s changes.

The paired study reproduces every snap in all 51 original 2026 featured games from their Week 1 saves. It captures both units, coach’s call and the original ball seed for each legal dropback. Each featured passer takes 16 draws per filed dropback. The 651 authentic Hart plays alone reproduced all 179 pressures, 46 sacks for 274 yards and 43 scrambles for 392 yards. On his 10,416 paired dropbacks, using only his eventual 91.16 speed kept all 3,079 pressures but changed 739 scrambles to 690 and 779 sacks to 811. Coming off a covered read early produced 497 sacks. Waiting longer for the next route produced 757. A short-first versus vertical-first preference produced 640 versus 885. Changing only his age from 32 to 35 reproduced every original result. His actual maturation in speed, awareness and patience and his annual workloads are recorded separately. The other two quarterbacks have their own matched controls. [Hart](same-drops-72251.json) · [Powell](same-drops-46351.json) · [Chang](same-drops-29426.json)

All 594 featured-game scrambles were pressured. None ended in a recorded slide. The same sample had 170 slides on 705 option keeps. By contrast, among 415 penalty-free NFL scrambles in the 2022 Weeks 1–9 tackling collection, 88 had an actual `qb_slide` frame. The median gain was seven yards and the median nearest-defender distance on that frame was 1.85 yards. Six of 27 third-down slides ended short. Both fourth-down slides converted. These are tracked, matchable plays. The pressure comparison uses the full 2024 regular season and the published participation flag. [NFL tracking and examples](nfl-tracked-scrambles.json) · [NFL dataset and sampling](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data) · [NFL pressure probability](https://www.nfl.com/news/next-gen-stats-introduction-to-pressure-probability)

The league’s rule makes an inbounds slide dead at the ball’s position when the runner goes down. Buffalo’s coach described when to slide as a situational quarterback choice. A sideline exit, an inbounds slide and a real tackle have different consequences for the game clock and contact. [Official playing rules, Rule 7, Section 2](https://media.nfl.com/content/dam/communications/Official%20Playing%20Rules/2025%20Official%20Playing%20Rules.pdf#page=33) · [Buffalo on scramble decisions](https://www.buffalobills.com/news/quick-hits-trust-in-josh-allen-s-scramble-decisions) · [Scramble finishes](https://github.com/MPags02/sunday-personnel/issues/135) · [Unpressured decisions](https://github.com/MPags02/sunday-personnel/issues/136)

```text
python career.py ENGINE SAVES/seed-72251 --seed 72251
python career.py ENGINE SAVES/seed-72251 --club 22 --quarterback 2201 --years 4
python career.py ENGINE SAVES/seed-46351 --seed 46351
python career.py ENGINE SAVES/seed-46351 --club 27 --quarterback 2702 --years 4
python career.py ENGINE SAVES/seed-29426 --seed 29426
python career.py ENGINE SAVES/seed-29426 --club 18 --quarterback 1803 --years 4
python summarize.py SAVES public-careers.json
python nfl.py NFL_TRACKING_PARQUET_FOLDER NFL_PBP_CSV_GZ_FOLDER PARTICIPATION_PARQUET_FOLDER nfl-tracked-scrambles.json
```

For `main.swift`, build PersonnelCore with testable symbols and link the study against that module. Copy `2026-opening.checkpoint` to an empty directory under the career’s original `UUID.career` filename. Run the executable with that directory, the quarterback’s ID, the later speed and patience from `public-careers.json`, and an output JSON filename. The runner stops if even one featured play differs from its normal saved gamebook. The season simulator for the published controls was `3771efd`.

Hart took a sack on 25.3% of his charted pressures at his original speed and 26.3% at his later speed. The median loss stayed six yards and the 90th percentile stayed nine. The early-outlet and patient arms produced 18.2% and 24.8% sacks per pressure. Powell’s two speeds both produced 13.2%, and Chang’s decline moved his rate from 23.7% to 24.2%. The raw loss histograms are in each passer’s matched file above.

## Testing the finish of a scramble

The first trial allowed a slide on seeing the nearest defender approach, including plays where the runner already had the edge. Across 544 games it surrendered eight of 24 potential scramble scores and 74 of 521 first downs. The revised decision uses the defender’s actual closing angle. A QB who clears the underneath defender keeps his runway. A high safety who reaches the path farther downfield presents another decision. The quarterback can stay up near the marker or goal line or when an inbounds finish would consume the final clock. [First trial](projected-first-defender-trial.json) · [Revised trial](closed-lane-finishes.json)

In two calendars the revised version produced 305 slides on 1,488 scrambles (20.5%). Its median slide gained six yards. Across all 40,134 matched passing plays, the release time, pressure time, passing decision and scramble decision remained identical. The quarterback gave up 448 total scramble yards compared with running on, including 13 first downs, all on first or second down, and two touchdowns. The same snap comparisons preserved 2,785 sacks for 16,625 yards. Each slide ended inbounds with no credited physical tackle and lower contact exposure for the passer. [Per-season and per-down results](closed-lane-finishes.json)

Reopening the Windows gamebook showed Big Bend’s Eric Hart sliding for 19 yards on third-and-one in the fourth quarter. Film, his individual snap list and the team rushing box all showed the finish in their result column. The same package reopened an older seven-yard Hart scramble with its original description on all three screens. [Slide on the three screens](reopened-scramble-slide.json) · [Older game](reopened-historical-scramble.json)

The three complete four-season Windows replays produced 113 slides on 587 scrambles (19.3%) across 204 featured games, alongside 296 named tackles, 52 sideline exits and 207 slides on 774 designed keeps. Nineteen of 25 third-down slides converted and both fourth-down slides converted. All 113 remained inbounds without a score or contact tackle. The original careers had no scramble slides on 594 plays. The two career sets took different paths after plays changed field position and exposure, so the exact same-call comparison above measures the effect of the finish itself. [All twelve reopened seasons](slide-careers.json)

```text
python film.py ENGINE WEEK_ONE_FILE NEW_DIRECTORY rendered-slide.json --slide
python film.py ENGINE OLD_GAMEBOOK NEW_DIRECTORY rendered-old.json --reopen-only
```

Compile `postescape.swift` against testable PersonnelCore symbols from the candidate. Give the executable an output JSON filename. Each completed dropback reuses the same ball seed, personnel and play call with and without the slide choice. The 2024 participation pressure flags cited above are courtesy of FTN Data via nflverse. The 2022 participation flags are courtesy of NFL Next Gen Stats via nflverse. [Data attribution](https://nflreadr.nflverse.com/reference/load_participation.html)
