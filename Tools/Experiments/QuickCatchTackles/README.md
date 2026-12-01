# A shallow completion with a nearby defender

The game lets too many receivers reach the line to gain after catching the ball one to three yards short on second-and-6 through second-and-9. In twelve new careers, 160 such completions identified a receiver and none recorded a primary catch-point defender. One example is included with its seed, week and snap.

This experimental branch computes a potential nearby tackle for a primary defender on short completions. It keeps the throw and catch decision intact on that snap. Playing entire schedules again changes later possessions, so the two columns describe distributions and contain different individual catches.

| Across 612 games per version | Before | Trial | Five NFL regular seasons |
| --- | ---: | ---: | ---: |
| First down after the catch 1–3 yards short | 299/469 (63.8%) | 294/428 (68.7%) | 751/1,507 (49.8%) |
| Zero or fewer yards after these catches | 22.6% | 19.4% | 30.5% |
| Third-and-one snaps per game | 2.20 | 2.08 | 3.14 |

We kept the existing game behavior. Assigning the nearby tackle through this path moved all three measures farther from the NFL sample. The next comparison should hold the receiver, ball flight and defender fixed on an individual catch and inspect his approach angle before changing how tackles resolve.

## Reproduction

Use the [existing season observer and NFL comparison](https://github.com/MPags02/sunday-personnel/tree/1f1ecf094123a18c7fb7fbb79f640d9753bc79cd/Tools/Experiments/ScoringAcrossTheLeague/SecondDown) on this branch and on its parent. Repeat the original 24 jobs starting with seed 812471 and 12 new jobs starting with seed 917323. Both sequences advance by 157 and cycle through all three job offers. The optional catch observer in this directory uses the same first two arguments and writes the selected events as JSON. The totals and exact denominators are in [outcomes.json](outcomes.json).
