# The linebacker and the climbing lineman

Diego Carroll met Mohamed Gray three yards behind the line in Week 4. The run ended at minus one. Reopening the game shows Carroll beating Aidan Baldwin to the gap. Carroll received one rushing tackle for loss. In Week 1, Isaac Alexander got across Carroll first. Ahmad Fox recovered a yard after another defender met him in the backfield. [Reopened game film and seasons](windows-seasons.json)

In the original public game, a playside guard or center could lose the runner’s track to a defensive tackle, and the offensive tackle could lose it to an edge. A regular second-level fit could also put a linebacker behind the line. But on 2,591 ordinary carries classified as early penetration in one full calendar, no linebacker made the first contact. This issue concerns the read before the collision. The existing held-wrap mechanic still handles the distance a back travels through a tackle. [Original game source](https://github.com/MPags02/sunday-personnel/commit/ebcde828c4a5df1698dcabb244da782b2f6f62f4) · [Previous first-contact study](https://github.com/MPags02/sunday-personnel/blob/cbfa1f0e49f9bf9a8f8b4934dd9623a87e93af05/Tools/Experiments/LinebackerAtHandoff/held-contact.md)

## What the football evidence supports

NFL tracking identified 55 losing running-back handoffs with an inside linebacker within 1.5 yards at first contact and an official tackle or assist. Their median movement downhill by the handoff was 2.03 yards. On 375 gains of three or more with the same eligibility it was 0.92. Myles Jack, for example, started 4.09 yards deep and met Joe Mixon 2.94 yards behind the line. Tracking proximity alone cannot assign a block. Eagles film shows Chicago's second-level blockers climbing against downhill linebackers and a successful Washington center climb that removed Nigel Bradham from the run. [Tracking definitions and named plays](https://github.com/MPags02/sunday-personnel/tree/d46edba8fdb563da9ed371bd1460c46dca69e264/Tools/Experiments/LinebackerAtHandoff) · [Chicago run film](https://www.philadelphiaeagles.com/news/eagle-eye-how-the-defense-kept-the-bears-down-19864732) · [Washington combination block](https://www.philadelphiaeagles.com/news/eagle-eye-it-s-not-the-wide-9-17913747)

On 57,997 regular-season NFL RB carries in 2021–25 after excluding fumbles and flagged plays, 5,313 lost yardage. Of 5,230 with a named first tackle-for-loss entry, 1,182 went to a defender listed at middle or inside linebacker and another 234 to an outside linebacker. Season designations do not establish snap alignment. The simulator comparison below uses ordinary handoffs and excludes its separately identifiable option gives and short-yardage fronts. [Position counts for each season](nfl-2021-2025.json) · [Public play data](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [Season roster data](https://github.com/nflverse/nflverse-data/releases/tag/rosters)

## Which contact gets credit

The playside interior shade determines which of the center or guard stays with the defensive tackle and which releases. Their strength, recognition and technique affect how soon the climber can reach the linebacker’s shoulder. The actual base or nickel alignment determines the linebacker’s starting position. His recognition, acceleration, lateral distance and the back’s path from the exchange determine whether he can meet the carrier behind the line.

The first model accepted a lead of one tracking frame. It sometimes changed the established front collision while both defenders were reaching the same yard. The second requires a full yard of separation along the runner's actual upfield path. An already penetrating lineman across at the exchange keeps his contact. An established short-yardage assignment, option exchange and developing cutback keep their own reads. A sealed linebacker can appear in film without receiving any tackle credit. The runner can break the first hit or recover yardage after it. [First model](https://github.com/MPags02/sunday-personnel/commit/3eb8018a9588f045693a9a30768c0ef2cb18a591) · [One-yard separation](https://github.com/MPags02/sunday-personnel/commit/5f6e6c7b8aa45610c6fdd20dda3721bf04a965b4)

| Three held-out schedules, 816 games per version | Original | One-frame lead | One-yard lead |
| --- | ---: | ---: | ---: |
| Named ordinary handoff losses credited to LB | 230 (10.4%) | 754 (29.0%) | 566 (22.7%) |
| Credited to DT / EDGE | 1,193 / 607 | 1,093 / 555 | 1,133 / 599 |
| LB beats climb / climber seals | — | 744 / 2,005 | 472 / 1,123 |
| Broken first tackles after a beaten climb | — | 78 | 51 |
| Yards per RB carry | 4.312 | 4.300 | 4.303 |
| RB gains of 20+ / 40+ yards | 768 / 127 | 788 / 127 | 793 / 126 |
| RB rushing TDs | 1,042 | 1,056 | 1,053 |
| Total points | 34,948 | 35,131 | 34,932 |

On the final version, 340 of the 472 beaten climbs resulted in a rushing loss credited to that linebacker. The fastest arrival did not guarantee the stop. Both inside (408) and outside (64) tracks produced contact. The three held-out league rushing leaders finished at 1,747, 2,319 and 2,132 yards. These schedules retain their opening personnel. A 2,319-yard season remains an outlier. [Held-out schedules](holdout.json) · [Three separate calibration schedules](calibration.json) · [Named plays across all six schedules](calendar-witnesses.json)

In a separate full-event comparison, seed 28501 had 154 entirely identical games and 118 whose first physical difference was a linebacker winning the race. Six of those 118 filled an originally anonymous collision. Earlier unchanged plays included 390 recorded wins by a front defender already across at the exchange, 1,528 broken first tackles and 211 cutbacks. On one changed outside run Miles Hughes beat Blake Francis and met José Bowen at minus three, stopping him at minus one. On an inside run Quincy Cameron broke Oliver Holt's tackle and gained three. [First physical change after identical histories](matched-prefix.json)

## A depth-chart choice in a real save

The included 2026 Week 1 save came from accepting Atlantic Reach’s offered GM job in the original 28501 league. The more recent opening generator offers different clubs. The save has Diego Carroll (79 recognition, 80 speed, 63 strength) at LB1 and Brett Joseph (68, 69, 68) at LB2. Four independent Windows careers accepted that chart or promoted Joseph, each using identical input bytes. The game resolved the season's packages, injuries and opponents’ replies. Every named rushing TFL in all 68 gamebooks was checked against the individual boxes. Both players' team totals were checked again after reopening each season review.

| Depth chart | Original rushing TFL, Carroll / Joseph | New rushing TFL, Carroll / Joseph | New wins on the climb, Carroll / Joseph |
| --- | ---: | ---: | ---: |
| Carroll LB1 | 2 / 1 | 6 / 1 | 2 / 0 |
| Joseph promoted to LB1 | 1 / 4 | 5 / 5 | 1 / 0 |

Joseph took 1,080 scrimmage snaps after his promotion. Climbing blockers sealed him on 11 measured challenges. His five rushing TFL came on other assignments. Carroll’s Week 9 stop as LB2 came against Brandon Kim after beating Corey Berry. The film identifies the block separately from the primary tackler. Saved older plays retain their originally recorded assignments. [Windows player and unit receipts](windows-seasons.json)

## Replay

Run the two packaged-game comparisons with a fresh directory for each save. Each opens its own copy of the included fictional league. Repeat with a Windows engine built from the original commit for the other two seasons.

```powershell
python -B season.py $candidateEngine .\gap-default
python -B season.py $candidateEngine .\gap-joseph --raise-joseph
```

Compile `main.swift` and `prefix.swift` separately against each version’s release PersonnelCore module. The same observer runs on the original and both candidate versions. From this experiment folder on macOS, for example, build once per checkout.

```sh
swift build --package-path ../../.. -c release
products=$(swift build --package-path ../../.. -c release --show-bin-path)
swiftc -O -I "$products/Modules" main.swift "$products"/PersonnelCore.build/*.o -o gaps
swiftc -O -I "$products/Modules" prefix.swift "$products"/PersonnelCore.build/*.o -o gap-prefix
./gaps 28501 843917 71318 962003 405793 1127017 > candidate.json
./gap-prefix 28501 > candidate.tsv
python compare.py original.tsv candidate.tsv
python summary.py original.json pilot.json candidate.json 962003 405793 1127017
```

`nfl.py` reads the five play-by-play and matching season roster CSVs with DuckDB. `HandoffGapReadTests` exercises both playsides, faster and slower recognition, stronger and weaker climbers, broken tackles, earlier front wins and uncharted saved plays. One hundred focused football, depth, health and season-work regressions passed.
