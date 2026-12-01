# Can an attached tight end change an outside handoff?

Blue Ridge faced third and two at the opponent’s 18 in Week 6. Griffin Patterson and Jonathan Ford were both on the field. The run gained five behind Mitchell Cameron against Mitchell Durán. In Week 7 Port Union gained five with Abraham Graham and Easton Myers both on the field. Its outside block was Christian Torres against Marcel Liu. The gamebooks track the tackle's matchup. Their presence alone cannot establish that either tight end made a block. [Two ordinary Windows games reopened through the current game](ordinary-gamebooks.json)

The paired experiment changes only the second healthy tight end’s power on each club, from 50 to 90. Staff, other attributes, depth and game seed are held fixed. Play both games from the opening kick. Count the first differing event when the formation, on-field IDs and handoff agree. Stop the pair there, before the games acquire different histories.

| Matched opportunities | Identical play events | Changed gain |
| --- | ---: | ---: |
| All 13,677 handoffs with two tight ends and the changed end on the field | 13,674 | 1 |
| 1,735 with two yards to go or inside the five | 1,735 | 0 |
| 540 marked outside handoffs in the short-yardage front | 540 | 0 |
| 851 passes on which the changed end was assigned the pickup | 474 | 32 |

Across 3,200 paired games the observer tracked 174,417 identical events before divergence. Brandon Gates and Kenneth Anderson each had one handoff with a changed tackle or run read but the same 13-yard gain. On Mason Stokes's handoff, the gain changed from 52 to 50. All three original event pairs are preserved. The 540 marked outside runs never credited the changed end with the outside block. The pass result is a positive control. [Events and counters](released-blocking-power-with-different-handoffs.json)

The released short-yardage outside lane reads the tackle and defensive end. The goal for a coaching trial is to model the separate job of an attached end against a force defender when their paths meet. Keep the tackle’s edge assignment, the unblocked option read, inside plays and the choice to release on a pass. Baltimore’s coaches describe both front-side and backside jobs. Pittsburgh’s 2024 review describes two different tight ends playing together. Those accounts establish the role; they do not provide an effect size for the simulation. [Ravens coaches](https://www.baltimoreravens.com/news/transcripts-ravens-training-camp-availability-8-5) · [Steelers’ season review](https://www.steelers.com/news/steelers-position-reviews-tight-ends-relied-on-heavily-freiermuth-washington)

Compile main.swift against a testing-enabled PersonnelCore, then run:

```sh
./matched-handoffs 3200 output.json
```

## Candidate for the outside run

On an ordinary short-yardage handoff to the outside from two-tight-end personnel, the playside attached end can be assigned the playside shoulder defender. The tackle still handles the defensive end. The additional matchup weighs whether the tight end can establish outside leverage, using his strength, technique and speed against the force defender. The resulting adjustment to the lane is signed and bounded. The relative influence is an experimental tuning choice. The optional film item names both players. An older gamebook without the assignment keeps its original chart.

The candidate uses the existing two-tight-end lineup. Test the effect of the block on the field before judging a separate personnel substitution. The ClubSeasons observer uses the same ordinary interview offers as the availability study. It measures gains and conversions on charted outside runs, checks all named players were on the proper units, and records the rest of the carries and team scoring. [Open playtest](https://github.com/MPags02/sunday-personnel/issues/111)

## What changed on the field

In 3,200 new pairs on the trial engine, changing only the second tight ends’ power from 50 to 90 changed the gain on 52 of 520 marked outside runs. The released engine produced identical events on all 540 such runs in its own 3,200 pairs. Each pair stops at its first different play. The two builds therefore have different numbers of comparable snaps. In the trial, the studied end was the recorded blocker on 251 of the 520 runs. [Released pairs](released-blocking-power-with-different-handoffs.json) · [Trial pairs](final-proposed-blocking-power.json)

The table follows three sets of GMs from opening day through their actual 17-game seasons. Each entry reads released game → trial. The final twelve careers used new seeds and rotated through the first, second and third interview offers before any outcomes were inspected.

| Careers | Outside carries | Yards | Converted | TD | Club points, all plays |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Eight initial offers](ClubSeasons/released-openings.json) · [trial](ClubSeasons/final-openings.json) | 74 → 64 | 173 → 133 | 29 → 31 | 3 → 6 | 2,545 → 2,493 |
| [Twelve across four schemes](ClubSeasons/released-all-schemes.json) · [trial](ClubSeasons/final-all-schemes.json) | 57 → 50 | 140 → 118 | 27 → 23 | 2 → 2 | 3,396 → 3,258 |
| [Twelve fresh offers](ClubSeasons/released-holdout.json) · [trial](ClubSeasons/final-holdout.json) | 33 → 62 | 132 → 212 | 19 → 31 | 0 → 1 | 3,645 → 3,582 |

The trial identified both players on 174 of the 176 outside carries. The observer checked every named blocker and defender against their units. Two plays had no additional assignment. Across the 544 team games, the trial clubs scored 253 fewer points. After an early play changes, later drives can begin with different field position, personnel and scores. That season-level scoring difference deserves another check before changing the released engine. [Holdout starting jobs](ClubSeasons/jobs-holdout.json)
