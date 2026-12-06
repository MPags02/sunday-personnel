# Season-six sack rates after reversing technique growth

The replay reused eight careers on public `4064ddf8`. Each comparison used the same 2,176 season-six fixtures, game seeds, team rosters and playbooks. All eight unchanged careers exactly reproduced their official attempts, sacks and charted pass plays. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47634709829) · [Released-talent study](https://github.com/MPags02/sunday-personnel/blob/a459e17a0cc03d85bfc3d9a053aa48cf63923a04/Tools/Experiments/RushingCareerDrift/released-talent-rush-sack-trends.md)

For each career and position, the replay measured the difference in snap-weighted technique between seasons one and six. It reversed that shift on copies of the season-six players, keeping the other skill inputs in each copy. Each position’s shift comes from its observed pass exposures. All variants ran through the normal game resolver, so their reads and outcomes could respond to the changed matchup. [Per-seed inputs and observer](https://github.com/MPags02/sunday-personnel/tree/4dbcd2ceab1f81cf11115b99c4623eebc50ca539/Tools/Experiments/SacksAcrossSeasons)

The unchanged official sack rate fell from 7.87% in season one to 6.06% in season six.

| Technique shift reversed | Sacks | Official attempts | Sack rate | Charted pressure rate |
| --- | ---: | ---: | ---: | ---: |
| Unchanged season six | 9,686 | 150,029 | 6.06% | 29.11% |
| Quarterbacks | 9,860 | 151,354 | 6.12% | 29.25% |
| Tackles, guards and centers | 10,267 | 149,160 | 6.44% | 30.37% |
| Edge rushers, defensive tackles and linebackers | 9,054 | 150,291 | 5.68% | 27.74% |
| All three groups | 9,813 | 151,166 | 6.10% | 29.12% |

The sack denominator is official attempts plus sacks. The pressure denominator is the count of plays with charted pass evidence. Changes below are percentage points computed within each seed against its unchanged season-six control. The mean weights eight seeds equally and the interval comes from 10,000 paired seed resamples.

| Technique shift reversed | Sack rate change | 95% interval | Seeds with more sacks per dropback | Charted pressure rate change |
| --- | ---: | ---: | ---: | ---: |
| Quarterbacks | +0.048 | -0.050 to +0.156 | 4 of 8 | +0.129 |
| Tackles, guards and centers | +0.374 | +0.226 to +0.516 | 8 of 8 | +1.258 |
| Edge rushers, defensive tackles and linebackers | -0.385 | -0.615 to -0.171 | 1 of 8 | -1.377 |
| All three groups | +0.033 | -0.189 to +0.227 | 6 of 8 | +0.012 |

Reversing blocker technique growth raised sacks in all eight careers and increased charted pressure by 1.26 points. Reversing rusher technique growth reduced both metrics. The quarterback technique effect was smaller and its interval included zero. Reversing all three shifts together restored little of the original 1.81-point decline. Player turnover and passing situations need separate comparisons. #323 remains open.
