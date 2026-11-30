# What jobs do the two tight ends actually play?

Twenty ordinary GM careers completed 340 regular-season games for their user clubs on engine 4883104. The first eight took the first available job for each seed. The second twelve chose three ordinary interview offers in each of the game's four starting offensive schemes. Only the user's offense enters each sample. Seasons played independently, including roster moves, injuries and coach decisions.

| Sample | Qualifying two-TE plays | At least one seldom-targeted TE | Two frequent targets |
| --- | ---: | ---: | ---: |
| 8 first-offer careers | 3,152 | 174 (5.5%) | 733 (23.3%) |
| 12 careers across four schemes | 2,570 | 428 (16.7%) | 727 (28.3%) |
| NFL 2023 | 3,428 | 1,175 (34.3%) | 484 (14.1%) |
| NFL 2024 | 4,077 | 1,110 (27.2%) | 886 (21.7%) |

Require one running back, two wide receivers, two tight ends, and eleven named players on both sides on a regulation scrimmage play. For each TE, use his previous eight regular-season weeks of on-field team dropbacks with that team. Both players need at least 40. A seldom-targeted player drew a throw on at most 8% of his prior opportunities. A frequent target drew one on at least 15%. This compares offensive usage with previous tape in the same units as the NFL study. It cannot tell whether a player on a particular unthrown route beat his defender. [NFL sources and observer](https://github.com/MPags02/sunday-personnel/tree/baace32d213118993f010226864a18af82f22ce4/Tools/Experiments/TwoReceivingTightEnds)

Different blocking and receiving jobs already appear. High Desert's Colby Burton had 199 recorded protection assignments and 59 targets on 389 dropbacks. Teammate Keane Chapman had 122 and 99 on 574. In Port Union's max-protection offense, Miles Salazar drew 36 targets on 403 dropbacks, with 23 recorded pickups. Quentin Fowler drew 61 on 532 and recorded 153 pickups. These are named pickup assignments. A low target count alone does not show how often a player protected.

The frequency of a low-usage second receiver depends strongly on which fictional teams and weeks are sampled. Both samples have fewer such plays than the two NFL seasons. To test an offensive change, follow the cost of assigning the same TE as primary receiver, outlet or protector, who releases in his place, and how that affects protection and carries. Keep a legitimate receiving pair available to a coach who has one.

Compile this observer against a testing-enabled PersonnelCore from the recorded version. Pass a comma-separated list of seeds and an output filename, or pass `balanced` to exercise all four schemes. The observer accepts an actual interview and advances the regular season. It measures every TE on the featured offense from the actual gamebooks.

```sh
./tight-end-jobs 76214,80856,68112,95179,44851,51902,83610,71264 eight-club-seasons.json
./tight-end-jobs balanced twelve-clubs-four-offenses.json
```

[First-offer careers](eight-club-seasons.json) · [Coverage across schemes](twelve-clubs-four-offenses.json)

## Two-end protection trial

On calls that reserve an extra protector and put two actual tight ends and a back on the field, the coach weighs all three before naming the primary receiver. His choice reflects the exposed edge, the player's protection ability and the receiving opportunity the offense would surrender. On an attached-end primary route the other end can release. An interior protection adjustment can still reserve the back. The QB and receivers play out the same protection, progression, contact and outlet rules using the chosen assignments.

The trial observer counts individual pickup assignments and first reads alongside team dropbacks, pressures and sacks. It also counts targets for a primary end who releases while a teammate protects, and targets after a helper makes contact. Reuse the same seed and interview selections as the released observer. [Open offensive playtest](https://github.com/MPags02/sunday-personnel/issues/104)

## Results in paired careers

We replayed the same 20 job offers for a full regular season on each version. Golden Gate's Marcus Barker picked up a rusher on 173 snaps in the trial, up from 76. Teammate Owen Burton drew 121 throws, up from 77. The choice can create two distinct jobs on one team.

| Featured offense | Plays with a seldom-targeted end, released → trial | Two frequent targets, released → trial | Sacks per team dropback, released → trial |
| --- | --- | --- | --- |
| First eight offers | 174/3,152 → 40/3,153 | 733/3,152 → 1,092/3,153 | 309/5,276 → 301/5,308 |
| Twelve offers covering four schemes | 428/2,570 → 334/2,242 | 727/2,570 → 603/2,242 | 560/7,516 → 621/7,313 |

The change moved both samples farther from the observed NFL frequency of two-end sets with a seldom-targeted receiver. Sack rate across the four-scheme sample rose from 7.5% to 8.5%. These are matched starting careers. Outcomes, injuries and subsequent game situations can diverge. The trial stays on its experiment branch. The next question is which second tight end the coach puts on the field and whether the actual depth chart offers a blocking specialist. [Individual assignments, pressure, scoring and all 680 team games](assigned-protector-comparison.json)
