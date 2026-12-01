# Pursuit when a quarterback runs near the goal line

On calendar 72251 Eric Hart took off from 5.47 yards behind scrimmage against quarters. Linebacker Garrett Baldwin held his pursuit matchup, but the first meeting was set at least six yards downfield. Hart only needed five to score. The previous implementation also placed the high safety 13, 15 or 17 yards downfield before accounting for movement. From the same five-yard line Gavin Johnson was stopped by Alonzo Nash at the one. [Four complete-game controls](before-gamebooks.txt) · [Issue 143](https://github.com/MPags02/sunday-personnel/issues/143)

The three simulated calendars produced touchdowns on six of seven clean-pocket QB runs from the one through five and seven of fourteen from the six through ten. In the 2023–25 NFL regular-season gamebooks with explicit FTN pressure flags, quarterbacks scored on 29 of 55 and 27 of 72 such runs. Both samples had a median of six yards across all field positions. These outcomes condition on a quarterback already taking off. [Field-position records](before-2023-25.json)

In the NFL’s 2022 Weeks 1–9 tracking, one can see actual players between the runner and the goal at the first frame the QB crossed scrimmage. For the straight corridor we used defenders ahead of the line, up to the goal and within five lateral yards of the ball carrier. From the six through ten all five runs with a defensive back or linebacker in this corridor fell short, and both runs with none scored. From the one through five nine of twelve with a defender in the corridor still scored. Josh Allen scored from the four with Bobby Wagner 3.26 yards deep and 0.38 wide at the crossing. Lamar Jackson gained two from the four with Damar Hamlin 1.21 deep and 0.54 wide. Position at the crossing does not establish which player made a tackle, the earlier pressure or where the quarterback subsequently cut. [Named frames](tracked-defenders.json) · [NFL tracking data](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data)

Defenders retain receiver responsibilities while the QB can still throw. In his September 2017 conference call, Bill Belichick described how coverage assignments and the rush respond to receivers moving with the scrambling QB. His 2012 red-area discussion describes the risk of calling coverage tight enough to take away the throw but letting the quarterback run. [Coverage responsibilities](https://www.patriots.com/news/transcript-bill-belichick-conference-call-9-25-308411) · [Defending the red area](https://www.patriots.com/news/bill-belichick-conference-call-transcript-182716)

## Reproduction

Compile witness.swift against the testable optimized PersonnelCore from 5fb740b. It runs four ordinary games and replays the scoring decisions with existing passing alternatives. The first-meeting range uses the same random draw and the full legal range of room in the original finish. The candidate must preserve the distinction between a failed attempt by the QB to beat his underneath marker, and the defender actually reaching him before he crosses the plane.

```text
python field.py candidate-gamebooks.tsv PLAY_BY_PLAY_FOLDER FTN_PARTICIPATION_FOLDER field.json
python tracking.py NFL_2022_TRACKING_PARQUET_FOLDER play_by_play_2022.csv.gz frames.json
```

The serialized simulator gamebooks come from the sibling CoverageScramble/paired.swift study. Both Python scripts use DuckDB.

## Tested pursuit at the goal line

The defender keeps his duties until the quarterback commits. A back staying in to protect leaves a different path for his marker than a receiver dragging him to the opposite flat. The QB’s starting depth and lane, the defender’s width and reaction, and both players’ speed determine whether they can meet before the goal. A high safety carrying a route or assigned to a bracket does not receive an extra pursuit opportunity. Where the defender’s usual depth already fits inside the field, his previous finish remains in use.

| Scramble starting spot | Original league | Candidate league | 2023–25 NFL |
| --- | ---: | ---: | ---: |
| Under pressure, opponent 1–5 | 83 TD / 88 runs | 57 / 87 | 14 / 22 |
| Under pressure, opponent 6–10 | 47 / 122 | 29 / 125 | 9 / 41 |
| Clean, opponent 1–5 | 29 / 31 | 21 / 30 | 29 / 55 |
| Clean, opponent 6–10 | 21 / 34 | 13 / 34 | 27 / 72 |

The simulated columns are eleven complete regular-season schedules (2,992 games per version). Average points per game moved from 39.29 to 39.19, sacks from 14,613 to 14,645, and sack yards from 87,697 to 87,936. On all 8,636 exact scramble calls the pursuit change preserved the decision, lane, pressure and decision time. On the 7,994 calls from 18 yards or farther it preserved every field on the passing record. Eighty-three former touchdowns became 23 underneath tackles, 41 safety tackles, nine slides and ten sideline exits. [Original calendars](original-calendars.json) · [Candidate and matched calls](candidate-calendars.json) · [Pressured NFL gamebooks](pressured-reference.json)

In a separate serialized comparison of 816 complete fixtures, 780 gamebooks matched on every event. In each other game, the first change was the gain on a scramble from the opponent’s 17 or closer with the same down, clock, quarterback, random draw and pressure state. There were 123,070 identical events before the first changed play. [Matched gamebooks](first-changes.json)

Garrett Baldwin’s earlier approach took away Eric Hart’s touchdown from the five. Hart went out at the three; the game assigned no tackle. Leandro Bates tackled Christian Hernández after three on the overtime snap from the six. Hernández still scored against Alonzo Nash from the one, and Nash’s earlier stop of Gavin Johnson still gained four. [Named film and outcomes](candidate-gamebooks.txt)

### Windows career

In a fresh Big Bend job, both versions played all 17 games and reopened their saves. Three saved weeks from the original season were then replayed on both builds. Week 9’s first change was Sun Valley’s scramble from the five, where Arthur Chen stopped the visiting QB at the two. In Week 16 Alonzo Barker again pressured Eric Hart at 2.23 seconds. Hart turned the edge, but Mitchell Chapman took him down for one yard where Hart had previously scored from the seven. The tackle appears on the game film, QB log, rushing log and Chapman’s defensive log. Week 18’s 17-yard Hart score and all 156 play summaries in that game matched. [Two complete seasons and three reopened games](windows-saved-games.json)

```text
original-seasons.exe original-calendars.json 616121 84217 72251 29426 46351 862 49581 35791 94132 8322 19842
candidate-seasons.exe candidate-calendars.json 616121 84217 72251 29426 46351 862 49581 35791 94132 8322 19842
python first_change.py original-paired.tsv candidate-paired.tsv first-changes.json
python windows.py PersonnelEngine.exe fresh-big-bend --seed 72251 --club 22
python windows.py PersonnelEngine.exe fresh-replay --pregame fresh-big-bend/before-week-16.checkpoint
```

Compile seasons.swift against each source. Define GOAL_LINE_PURSUIT on the candidate build to replay each actual call with its original underneath and safety finish. The first-change files are made by the sibling CoverageScramble/paired.swift observer.

The candidate still lets the underneath marker finish first when his pursuit draw holds, even on a play where the safety could arrive sooner. Among 57 clean runs with that held matchup, the safety had time to arrive before the finish on five, including one touchdown. Among 346 pressured runs there were 64 such opportunities, including 23 touchdowns. An available arrival is a chance to meet the runner. Awarding a tackle requires a finish in play. This is a separate comparison against this frozen candidate.
