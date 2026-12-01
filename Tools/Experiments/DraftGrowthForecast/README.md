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

### What can a real scout say about a player's rating two years out?

Each club reopened its real draft-night board and chose the highest-ranked prospect in each of eight position families within three rank bands (1–64, 65–128, 129–224). We filed the coach's preferred role film and a workout in a separate copy of the same unspent scouting session for each player. The eight boards produced 192 sets of observations. Each branch used the visits available to that staff.

Among the 71 selected and drafted players in the original unseen classes, 325 skills had a filed reading. Treating today's midpoint as a two-year projection missed the eventual grade by 5.04 points on average. Adding typical growth for a similar age, position and public rank reduced that to 4.37. Adding the widest ends of both ranges covered 97.2% of results but left the typical interval 20 points wide. [Filed reports and baseline forecasts](filed-draft-forecasts.json)

We then calibrated today's and future bands to the same nominal 80% coverage. Scouting errors were estimated from three training classes. Each class used development comparisons from the other two. On two fresh boards, 48 players supplied 219 readings. Future bands covered 80.8% and averaged 14.7 points wide. Average error was 4.81 points, down from 5.83 using the original filed midpoint. Speed coverage was 68.8%. In 35% of cases the future band was narrower than the equally calibrated present band. [Calibration by class and attribute](calibrated-scout-files.json)

We favor reporting typical two-year **change** beside an observed skill. Colby Hale, a receiving prospect selected 110th, had a catching grade of 63–81 from his film and workout. He played 735 offensive snaps as a rookie and 387 the next year. His actual catching skill went from 79 to 81.4. A second absolute rating band adds less information than explaining which traits could improve. Green Bay receivers coach Luke Getsy worked on efficiency in route breaks and releases with Davante Adams. In Philadelphia, Jeff Stoutland described Jordan Mailata learning to understand his assignments during his first season. Both are examples of a coach seeing a specific skill develop. [Adams and his position coach](https://www.packers.com/news/davante-adams-took-new-approach-to-prepare-for-2017-19379240) · [Stoutland on Mailata](https://www.philadelphiaeagles.com/news/jeff-stoutland-veteran-experience-combines-with-promising-youth-offensive-line)

### Reproduce the careers and reports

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

For the additional classes, use `record.py PersonnelEngine.exe new-careers 862071 1` and `record.py PersonnelEngine.exe new-careers 862187 2`, then run `opportunity.py` on each new class as above. Run `filed_projections.py record PersonnelEngine.exe ROOT/SEED reports/SEED.json` for each of the eight seeds after creating the reports directory. Run `filed_projections.py score career-output reports filed-draft-forecasts.json` and `calibrate_filed_ranges.py career-output new-careers reports calibrated-scout-files.json`. All measurements come from real game visits. Only the scorer reads future outcomes. [Filed observations from all eight staffs](scout-files)

Skill values at entry and after the second season supply the outcome that the study scores. The draft-time predictors use only public rank, position group and age. The rank groups split at 64 and the age groups at 22. Groups with fewer than 20 training players fall back to their broader group. The workload diagnostic uses charted offensive or defensive scheme snaps, which excludes kicking and special-teams work. The receipt breaks out every skill, every held-out class and the first tackle drafted after pick 96 in each class. [Complete results](held-out-draft-results.json)

## The outlook a GM actually reads

Two further careers use seeds 914603 (first job offer) and 914727 (third offer). Repeat the record, predraft roster and scouting commands above for each, saving the scouting file as `reports.json` in that seed’s directory. Then run `python score_displayed_changes.py results.json ROOT/914603 ROOT/914727`. The program reads each prospect’s published card and checks the change in the underlying skill after two full seasons. All 48 scouted players were drafted and tracked. Of 210 estimates, 159 finished within the printed range, 39 finished above it and 12 below. Movement speed finished above the range in 13 of 48 cases. [Individual draft grades and outcomes](actual-card-two-year-results.json)

In separate careers, Dallas Fox and Russell Dennis each had five measured skills on draft night. On reopening their rookie roster files the original current estimates were present but the two-year changes were absent. To reproduce from an already scouted draft-day save, run `python reopen_original_outlook.py ENGINE SAVE PLAYER_ID output.json`. [Dallas Fox](reopened-2027-rookie-2.json) · [Russell Dennis](reopened-2027-rookie-31.json)

The club-owned archive trial recovered all five current grades and all five growth ranges after the same pick, camp and roster reopening for both players. The new Windows roster file also showed Fox’s hand technique of 74–88, the +3 to +7 projection, and the 122 pass-protector reps behind his original rating on one line. Use the optional `--keep-week-one DIRECTORY` switch to retain the new, locally generated save for desktop inspection. [Dallas Fox after the change](rookie-file-with-preserved-outlook-2.json) · [Russell Dennis after the change](rookie-file-with-preserved-outlook-31.json)
