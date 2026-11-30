# How defenses line up against two receiving tight ends

Who plays the second tight end matters even when both offenses list one back, two tight ends and two wide receivers. In these games the difference mostly appeared in how often the defense played its fifth defensive back.

| Regular season | Both TEs frequently targeted | At least one rarely targeted | Change in five or more DBs | Change in exactly five | Change in six or more |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2023 | 484 plays | 1,175 plays | +23.3 pp | +21.4 pp | +1.9 pp |
| 2024 | 886 plays | 1,110 plays | +8.2 pp | +7.3 pp | +0.9 pp |

The table compares groups facing the same defense in similar down, distance, field and clock situations. Rates use the smaller group in each comparable situation as its weight. The 2023 comparison has 92 such groups and a total weight of 295. The 2024 comparison has 135 groups and a weight of 530. Counts in the first two columns include all qualifying situations.

Matching the offense as well gave +14.4 and +11.4 percentage points for five or more defensive backs. Comparable situations were scarce under that tighter filter, with weights of 33 and 71, respectively. Six or more backs changed by −3.0 and +1.6 points. Passing frequency changed too. These are associations. Personnel, opponents, injuries, offensive tendencies and coaching choices can all contribute.

## How to reproduce the comparison

Use the play-by-play and participation files for the same season. Decompress the participation CSV first. The script uses only the Python standard library. [nflverse play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [FTN participation via nflverse](https://github.com/nflverse/nflverse-data/releases/tag/pbp_participation)

```sh
python study.py play_by_play_2023.csv.gz pbp_participation_2023.csv > season-2023.json
python study.py play_by_play_2024.csv.gz pbp_participation_2024.csv > season-2024.json
```

Count the regular-season runs and passes in regulation that list all eleven players on each side. Exclude kneels, spikes and two-point plays. Count each tight end's on-field team dropbacks and targets over the previous eight regular-season weeks with that team. Require 40 prior dropbacks for each tight end. The frequently targeted group has two players at or above a 15% target rate. The rarely targeted group has a player at or below 8%. A low target rate alone cannot establish a player's blocking ability. The outputs also show the sensitivity to other thresholds.

Separate first and second down from third and fourth. Within each group, compare one to three yards, four to six yards and seven or more. Also split the red zone and last two minutes of either half. Offense and defense position labels establish personnel, not alignment or coverage.

## Implication for the game

For coach testing, put the same defense in the same situation against two different pairs of tight ends. Check the linebacker and slot defender who trade places, the resulting coverage matchup and what happens to their season workloads. Use the opponent's previous receiving work as information available to the coordinator. The wide change between these NFL seasons gives us little reason to impose a fixed pro-football percentage on every coach.
