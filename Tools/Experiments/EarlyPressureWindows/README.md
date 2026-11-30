# Is there an early throw before the first pressure?

Two ordinary 2028 careers anchor this study. Seed 51832 produced Leandro Bishop’s 101 sacks in Bayou Port. Seed 91327 produced Gabriel Emery’s 23 sacks in the same franchise in a different league. Both saves were played normally and reopened. The study repeats each passer’s 17 games on seven extra draws and keeps the matched play calls, personnel and seeds fixed. The alternate outcome never becomes the next down. [Original Bayou fixtures](https://github.com/MPags02/sunday-personnel/blob/d73669fd266ba6b8d3bdef3a7c610207f1652372/Tools/Experiments/BayouPassProtection/fixtures.ndjson) · [Independent fixtures with original final scores and play counts](independent-fixtures.ndjson) · [All play counts, treatments and named examples](../../../docs/playtests/early-pressure-on-the-actual-short-receiver.json)

## Could Bishop actually reach another receiver?

On 25 of Bishop’s sacks his first read was vertical, the short complement actually released, and pressure beat the primary read. We gave the complement its original route draw, named defender, safety help and the QB’s real eye-reset and release times. Starting the switch at the pressure itself left zero viable throws. Beginning 0.4 seconds earlier left five open, eight covered and twelve physically too late. Starting at the snap would have left twelve open, ten covered and three too late.

Including a released outlet and its actual assigned defender yields 18 sacks with an open short choice when the eyes start 0.4 seconds earlier. The other 83 had no open alternative by contact under these two route checks. Nine of the 18 also had a quicker-outlet call from the coordinator or the same defender threatening the same blocker in the preceding five passes. The outlet study uses the actual named players and the existing 1.35-second minimum to use the outlet. The game has no independent release-time chart for that back or end. Route and ball timing establish an opportunity, while pressure recognition, defender leverage and throw accuracy decide how it ends.

## What happened when the QB prepared one early look?

In the experimental resolver, the coach’s quicker-release call prioritizes its free outlet. Previously beaten protection can instead lead the QB to check the actual short complement of a vertical first read. The candidate identifies one receiver before checking separation. A pressured QB can throw inaccurately or lose the chance for a better pass. The candidate preserves a blocker staying in, a route that cannot be thrown before contact, and the QB’s final fourth-down opportunity.

| Same counted dropbacks, 0.4-second cue | Baseline sacks / pressures | Trial sacks / pressures | Passing yards | Interceptions |
| --- | ---: | ---: | ---: | ---: |
| Bishop’s actual 559 plays | 101 / 207 | 97 / 208 | 2,501 → 2,525 | 6 → 7 |
| Bishop’s 4,119 additional plays | 634 / 1,500 | 607 / 1,514 | 21,098 → 21,270 | 42 → 43 |
| Emery’s actual 640 plays | 23 / 108 | 23 / 103 | 4,308 → 4,311 | 5 → 5 |

Bishop’s official sack losses on the original plays fell from 592 to 562 yards. In Week 10, tackle Thomas Lewis lost to Jonah Nelson. One alert became a 12-yard completion to Calvin Holmes against Abraham Patterson. Another turned a former sack into an interception on a throw to Andrés Bryant against Bennett Patel. A 21-yard completion elsewhere shortened to 13. Even a correct early read can give up yards. Opposing passers over the 119 additional Bayou games went from 201 sacks on 844 pressures to 182 on 852.

On the 97 additional Bishop throws selected for an alert, changing only the named marker’s speed, awareness and technique by 15 points changed open windows from 62 to 47 (stronger) or 79 (weaker). Improving the originally threatening lane’s blocker by eight protection points restored the original read on 19 of 96 eligible snaps. The other lane, release and protection timing still mattered. Seven of those 96 plays became or remained clean against the stronger blocker.

## Why the fixed advance stays experimental

| Warning before the first pressure | Bishop sacks, 17 actual games | Bishop sacks, 119 extra games | Originally clean throws diverted, 119 games |
| --- | ---: | ---: | ---: |
| 0.25 seconds | 101 | 634 | 0 |
| 0.40 seconds | 97 | 607 | 14 |
| 0.55 seconds | 95 | 570 | 48 |
| 0.70 seconds | 94 | 566 | 71 |

The existing awareness-based eye-reset and arm clock made a 0.25-second cue unusable for Bishop. An earlier universal cue created more early throws and could move the QB off an originally clean completion. Real leverage varied markedly. In 122 NFL tracking games from 2021, 802 quick approaches had an assigned PFF blocker and a graded rusher within 2.5 yards of the passer from 1.3 to 2.5 seconds after the snap. At 0.4 seconds before that approach, 729 rushers remained within 1.5 yards of an assigned blocker.

An independent geometric check required two successive ten-Hz frames with no assigned blocker crossing a 0.85-yard corridor between rusher and passer. The rusher also had to close more than 0.25 yards over 0.2 seconds. At the 0.4-second observation, 226 of 802 met those conditions. Of those 226, 173 were still within 1.5 yards of a blocker. An edge can gain a path while a tackle remains beside him. These coordinates establish a possible path, not what a quarterback actually saw. A torso-angle comparison also gave similar sack fractions for front (95/316), side (71/232) and back (31/97) at a two-yard approach. A cue derived from the actual protection contest needs validation before this changes normal games. [NFL Big Data Bowl](https://operations.nfl.com/gameday/analytics/big-data-bowl) · [NFL definition of quick pressure](https://www.nfl.com/news/next-gen-stats-introduction-to-pressure-probability) · [Mike Tomlin on protections and hot reads](https://www.steelers.com/news/tomlin-on-mitch-mason-green-dot-guys)

## Replay

Generate the study source in one of three modes. Compile the generated Swift file against the baseline 7cb66e1 PersonnelCore library built with testing enabled. The ordinary game simulator supplies every play call and random draw. The windows probe checks the original decision and yards. The alert and controls probes assert original results for every untouched snap. Original-round scores and play counts are also verified on the 17 independent fixtures.

    python generate.py windows /tmp/main.swift
    ./windows-probe path/to/Bayou/fixtures.ndjson
    python generate.py alert /tmp/main.swift
    ./alert-probe path/to/Bayou/fixtures.ndjson 0.40 3027210
    ./alert-probe independent-fixtures.ndjson 0.40 2003
    python generate.py controls /tmp/main.swift
    ./controls-probe path/to/Bayou/fixtures.ndjson 0.40 3027210

Use the tracking directory containing per-game CSV archives, games.csv.gz and scouting.csv.gz. The two-yard run checks torso orientation. The 2.5-yard run measures blocker position and closing paths.

    python nfl_rush_path.py 2 /path/to/tracking play_by_play_2021.csv.gz roster_2021.csv
    python nfl_rush_path.py 2.5 /path/to/tracking play_by_play_2021.csv.gz roster_2021.csv
# A rusher clearing his assigned blocker before the throw

The separate shoulder study uses 7,540 measured 2021 regular-season dropbacks with a recorded snap and a throw or sack. It includes ordinary completions and incompletions, removes spikes and scrambles, and requires no eventual pressure grade to detect the warning. The defender must first get within 1.35 yards of an assigned blocker. Within 2.2 seconds of the snap he must then pass a blocker's shoulder along the line toward the quarterback, close by at least a quarter-yard in two tenths, and have that lane free of every pass blocker on two successive tracking frames. A quarterback 2.5 to 5.5 yards away has a potential warning. A short option is a route runner within 13 yards of the passer and between four yards behind and six yards beyond the line. Nearest coverage at least two yards away marks separation. A route can still be unavailable because of body position, another player in the passing lane or the quarterback's progression. These center-point thresholds are study assumptions. [NFL Big Data Bowl](https://operations.nfl.com/gameday/analytics/big-data-bowl/)

The shoulder cue fired on 642 plays. On 457 the same rusher subsequently reached the 2.5-yard radius before or at the throw or sack. On 181 he never reached it during the play. On four he had entered earlier. On the 241 plays with at least 0.4 seconds of warning, 158 had a separated short option, 17 had a covered short option, and 66 had no eligible short option. Forty of the 158 still ended in sacks. The 642 cue plays included 287 completions and 124 sacks. The named rusher received a pressure grade on 435. [Recorded counts and named plays](../../../docs/playtests/early-assigned-blocker-shoulder.json)

Matt Ryan faced the same Javon Hargrave–Jalen Mayfield matchup in game 2021091200. On play 231 the cue occurred 1.4 seconds after the snap and preceded the initial threat by 0.5 seconds. Ryan completed the ball to Calvin Ridley with Russell Gage also separated nearby. On play 4112 the same rusher cleared the same blocker with the same warning time. Kyle Pitts was separated from Eric Wilson and Ryan took the sack. In game 2021091212 play 421, Von Miller cleared Nate Solder at 2.2 seconds and Daniel Jones had no short route in the measured area. In game 2021091201 play 63, Josh Allen hit Cole Beasley before T.J. Watt could close. [Named controls](../../../docs/playtests/early-assigned-blocker-shoulder.json)

The current simulation records the named matchup, blocking help, starting rusher width and time to first pressure. Blocker hip position, the lane after initial engagement, and the passer's line of sight remain uncharted. Using the time of eventual pressure to issue a warning would misrepresent all three. This study makes no changes to normal game resolution.

```text
python shoulder.py TRACKING_DIRECTORY play_by_play_2021.csv.gz roster_2021.csv
```

