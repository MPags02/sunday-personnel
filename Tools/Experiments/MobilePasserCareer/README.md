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
