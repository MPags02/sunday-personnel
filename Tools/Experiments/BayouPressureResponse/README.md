# Bayou Port under early pressure

Bayou Port’s 2028 regular season ends with quarterback Leandro Bishop taking 101 sacks on 435 pass attempts. His 17 weekly rosters, coaching plans, health and original game seeds are available in the earlier [Bayou pass-protection study](https://github.com/MPags02/sunday-personnel/tree/d73669fd266ba6b8d3bdef3a7c610207f1652372/Tools/Experiments/BayouPassProtection). This experimental branch starts at 7cb66e1.

## What happened on the field

| Ordinary gamebooks | Charted dropbacks | Pressures | Sacks on pressures |
| --- | ---: | ---: | ---: |
| Bishop | 559 | 207 | 101 (48.8%) |
| Opponents in the same games | 661 | 102 | 28 (27.5%) |
| Independent league, both sides of 17 games, seed 91327 | 1,438 | 281 | 58 (20.6%) |

The Windows engine replayed the 2028 opening save through all 18 weeks and reopened Bishop’s original line. Four spikes explain the difference between his 431 charted throws and 435 official attempts. He lost 592 yards on sacks. Of 49 sacks where the first receiver eventually separated, only seven saw that route window arrive by first physical contact. On a Week 1 deep call, Isaiah Hale reached Bishop at 2.44 seconds. Tight end Taylor Andrade’s route opened at 2.98. The same game also had a short route to Walter Myers timed at 1.93, between the rush threat at 1.76 and contact at 2.08.

Bishop’s first receiver opened on 244 of 429 route windows that developed by the decision, against 374 of 598 for opponents. Jackson Garza opened on 38 of 90, Myers on 40 of 63, and tight end Walter Logan on 61 of 89. Putting Myers first on the WR depth chart produced 636 sacks on 1,475 pressures over the seven additional draws per opponent. The actual order produced 634 on 1,500. The coaching response also mattered. With a faster pass and an outlet, Bishop took 19 sacks on 52 pressures. With his unadjusted max-protection system, it was 82 on 154. Coaches reacted to previous pressure, so those two groups had different game situations.

## Did stepping up help?

The trial lets a quarterback hitch inside one outside rusher while staying on the original route. The interior must remain clear through release. The rusher’s redirect, QB’s footwork and developing route must leave enough time. The QB commits before learning whether the route opens. A completed step stays in the pressure count and produces a single optional film fact.

| Test on Bishop’s real club | Original | Pocket step |
| --- | ---: | ---: |
| Sacks, identical 559 original dropbacks | 101 | 100 |
| Sacks, identical 4,119 additional dropbacks | 634 | 625 |
| Sacks / pressures, full games on the original 17 draws | 101 / 207 | 102 / 213 |
| Sacks / pressures, full games on 119 further draws | 634 / 1,500 | 616 / 1,483 |
| Opponent sacks / pressures on those 119 draws | 201 / 844 | 205 / 847 |
| Earlier-outlet Bishop, sacks / pressures on those 119 draws | 439 / 1,400 | 435 / 1,413 |

On Week 10 snap 144, Jonah Nelson threatened at 2.80 seconds. Bishop stepped forward and threw incomplete to Myers at 3.37. Across all five original opportunities, another former completion and a scramble also became incompletions. None of the five steps came on pressure within 2.5 seconds. Across additional identical calls, nine sacks became two completions, five incompletions and two throwaways. An incompletion became an interception. This adds a plausible play while leaving the original extreme unresolved. Changing first-called outcomes can alter the rest of a drive, game and season.

An ordinary Windows career can diverge further as other clubs play, players get hurt and later weekly rosters change. The trial’s replay from the actual 2028 week-one save ended with Bishop taking 85 sacks on 183 pressures, with 411 attempts. The baseline from that exact save ended 101/207 on 435. The independent league’s featured gamebooks ended 52/277 compared with 58/281. Reopening that career showed the step on Week 17 game film. With 31 seconds left, Amari Bernard stepped inside Pedro Nash and found Walter Gaines for a 35-yard touchdown against Ian Hansen. Film retained Nash’s pressure and the scorer, passer and coverage credits. The Windows offseason also completed through retirement and a new year.

## NFL comparisons

FTN Data via nflverse charted 6,209 pressures in 20,116 joined 2024 regular-season dropbacks. Of the 1,314 official sacks in those plays, 1,313 had a positive pressure flag (21.1% of pressures). Will Levis led the 29 passers with at least 100 charted pressures at 41/126. The game’s clock compares a threat with the planned release. The two methods measure related situations with different criteria. NFL regular seasons from 2021–25 also produced 883 clean sacks losing two yards or fewer and 1,034 losing ten or more out of 5,709. On the original Bayou schedule Bishop and his opponents had zero losses of ten or more. [FTN participation source and licensing](https://nflreadr.nflverse.com/reference/load_participation.html) · [NFL Next Gen Stats pressure model](https://www.nfl.com/news/next-gen-stats-introduction-to-pressure-probability) · [Open sack-spot study](https://github.com/MPags02/sunday-personnel/issues/4)

A separate position-frame check used 122 NFL games from 2021 and PFF rush assignments. On an official sack or throw, the closest rusher had to have a PFF hurry, hit or sack and come within two yards of the QB. Of 656 approaches within 2.5 seconds, 150 QBs moved at least one yard and threw at least 0.3 seconds later. On 33 plays by 16 passers the QB moved 0.75–2.5 yards forward, under two yards sideways and threw 0.3–1.2 seconds later. Jared Goff had six, Matt Ryan three. These observed paths include more situations than the game’s outside-rusher trial. On sacks where the approaching rusher received sack credit and came within 1.1 yards, the median from 2.0 to 1.1 yards was 0.2 seconds (145 plays). Time through the tracking sack endpoint includes later control and the QB going down. [NFL Big Data Bowl](https://operations.nfl.com/gameday/analytics/big-data-bowl) · [Full study results](../../../docs/playtests/bayou-pocket-climb.json)

## Replay

Run the same experiment source on this branch and on its parent. Obtain fixtures.ndjson from the linked Bayou study. From this experiment directory run:

    swift run -c release BayouPressureResponse path/to/fixtures.ndjson 8

Each version runs 680 full games. Five arms change the quarterback’s preference, coach scheme, starting linemen’s technique or a legal WR depth ranking, one at a time, alongside the original club. The reporting separates officially scored spikes from charted throws.

To reproduce the play-by-play comparison, run the generator below and compile the resulting Swift file against a baseline PersonnelCore library built with testing enabled. It links the original game simulation, invokes the two resolvers on the same calls and seeds, filters out nullified plays, and verifies the original decision against each final gamebook. It reports every change and keeps pressure on both sides.

    python same_calls.py main.generated.swift

The public tracking script reads the games, PFF scouting assignments and per-game tracking files plus the 2021 play-by-play and roster.

    python nfl_movement.py /path/to/tracking play_by_play_2021.csv.gz roster_2021.csv
