# What can a GM project on draft night?

Six ordinary Windows careers each produced a 224-player draft. We followed all 1,344 selections through two offseason reviews. Three draft classes supplied the comparison groups. We then made forecasts for the other 672 players without using their future depth chart, health, skill values or development reviews. All 1,344 players could be located at both reviews.

| Forecast of change over two years | Average absolute error, rating points | Observations inside a nominal 60% range |
| --- | ---: | ---: |
| Typical gain for that skill across the league | 1.07 | 61.5% |
| Add the position group | 1.05 | 62.0% |
| Add age and public draft-board rank | 0.98 | 58.6% |
| Use position and the playing time that ultimately happened | 0.84 | 58.8% |

Each held-out player contributed six observed skill changes. For each skill, the forecast uses the median change of comparable trainees. The range spans their 20th through 80th percentiles. Age and rank reduced average error in each of the three unseen drafts. The final row measures how much the eventual workload helps explain. Its inputs become available after the draft.

### What happened to the linemen

| Recorded offensive snaps over two seasons | Offensive linemen | Median technique gain | Median awareness gain |
| --- | ---: | ---: | ---: |
| Under 100 | 44 | +1.51 | +0.91 |
| 100–799 | 13 | +2.66 | +2.36 |
| 800 or more | 69 | +5.00 | +4.64 |

These players earned their opportunities in separate careers with different coaches, injuries and competitors. The differences describe those outcomes. For a controlled example of changing one player’s starting opportunities, see the [three-season linebacker replay](https://github.com/MPags02/sunday-personnel/tree/5215b57da2de4575d5319f811c06b7655ec9bfb3/Tools/Experiments/ThreeSpringRoles).

Cam Jurgens offers a real example of why the type of opportunity belongs in a scouting projection. His line coach Jeff Stoutland described how playing guard beside Jason Kelce let Jurgens hear live protection adjustments before he became the starting center. Bucky Brooks described how scouts use film and coached workouts to evaluate which limitations a tackle can improve. [Stoutland interview](https://www.philadelphiaeagles.com/news/3-and-out-jeff-stoutland-explains-why-cam-jurgens-was-able-to-replace-jason-kelce-at-center) · [Brooks on tackle evaluation](https://www.nfl.com/news/tricky-part-of-ot-evaluation-is-production-vs-potential-09000d5d81eead0b)

### Could a GM spot that opportunity before the draft?

We reopened all six careers after the last free-agency round, before the first draft pick. For each club and position, we counted rostered veterans who had played at least 500 offensive or defensive snaps the previous year. Then we matched all 1,344 eventual picks to those rosters. The forecast covers 655 held-out players at offensive and defensive positions. Kicking specialists have a different path to playing time.

Of 126 held-out offensive linemen, the 30 drafted into rooms with fewer established veterans than starting spots played a median 1,130 snaps in two years and gained 4.34 technique points. The other 96 played a median 925 snaps and gained 2.92. Across all positions, adding the roster count to the forecast moved average error from 0.9803 to 0.9802 points. Two classes improved slightly and one became worse.

A draft card could show a GM which veterans a rookie must compete with. These six classes give little reason to narrow a skill projection merely because one projected spot is open. [Pre-draft competition results](pre-draft-opportunity.json)

### What changes after the rookie actually plays?

We forecast just the second season's skill changes for the same 655 players in the unseen classes. At their first spring review a club also knows how many offensive or defensive snaps each player earned. Adding that one observation improved average error in all three classes, from 0.559 to 0.548 rating points overall. Groups of comparable players yielded a slightly narrower middle range that covered 57.4% of the outcomes against a target of 60%.

Among offensive linemen, the 43 who had played no rookie offensive snaps gained a median 0.99 technique points the next year. The 24 with 1–499 rookie snaps gained 1.61, and the 59 with at least 500 gained 2.30. A first season of work supports a modest update. A GM can still change the depth chart, and injuries and staff changes can alter a player's opportunity. [Second-season results](after-a-rookie-season.json)

### Reproduce

Build the Windows game at `a848904`. Use a new output directory. Each job advances the regular season, accepts an available job if needed, drafts from the normal board and reopens both spring reviews. The same pick policy is used in all six careers.

```text
python record.py PersonnelEngine.exe career-output 621157 0
python record.py PersonnelEngine.exe career-output 621269 1
python record.py PersonnelEngine.exe career-output 621383 2
python record.py PersonnelEngine.exe career-output 735283 1
python record.py PersonnelEngine.exe career-output 735397 2
python record.py PersonnelEngine.exe career-output 735511 0
python compare.py career-output held-out-draft-results.json
python next_season.py career-output after-a-rookie-season.json
python opportunity.py career-output --engine PersonnelEngine.exe --seed 621157
```

Repeat the last command for each remaining seed. Run `python opportunity.py career-output --compare pre-draft-opportunity.json` to score the pre-draft roster counts. The room definition uses one starting QB, RB, TE and C, plus two each at WR, OT, OG, DT, EDGE, LB, CB and S. The 500-snap threshold and starting counts approximate a role.

Skill values at entry and after the second season supply the outcome that the study scores. The draft-time predictors use only public rank, position group and age. The rank groups split at 64 and the age groups at 22. Groups with fewer than 20 training players fall back to their broader group. The workload diagnostic uses charted offensive or defensive scheme snaps, which excludes kicking and special-teams work. The receipt breaks out every skill, every held-out class and the first tackle drafted after pick 96 in each class. [Complete results](held-out-draft-results.json)
