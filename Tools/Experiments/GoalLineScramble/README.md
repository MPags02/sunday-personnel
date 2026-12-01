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
