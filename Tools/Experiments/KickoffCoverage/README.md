# Kickoff coverage personnel

The [2025 play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp), [participation](https://github.com/nflverse/nflverse-data/releases/tag/pbp_participation) and [weekly rosters](https://github.com/nflverse/nflverse-data/releases/tag/weekly_rosters) are distributed by nflverse. FTN Data supplies 2025 participation, available via nflverse under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Run `python3 nfl.py` to regenerate the published counts. The asset hashes below identify the inputs for the snapshot.

| Asset | SHA-256 |
| --- | --- |
| play_by_play_2025.csv.gz | `c5d8ea60b5b9163a6db133a0a7a868fb4a325cda03a22e9e1cf620a6868ac280` |
| pbp_participation_2025.csv | `59069adfee7b0f464befba8a5e8be331e523633cc6a7ab403d37bcbcdfbe66ac` |
| roster_weekly_2025.csv.gz | `f3fbe6bb1b56a0f51c4b6d5793f8bc3b46da2d54c070572144b8771912eeaaec` |

The 2025 sample selects regular-season plays with a listed returner and return yards, and excludes descriptions identifying an onside kick or a safety restart. It identifies the coverage side by the listed kicker among eleven distinct participants, then maps the players' positions using the weekly roster for that club. Fullbacks and running backs share a group. The first credited tackler from the kicking club comes from the solo, primary-with-assist, or assist fields, in that order. Lineups and tackles describe different samples. Two of 2,076 ordinary returns lack a complete kicking lineup, and 16 have no credited tackle from the kicking club.

From the 2,074 complete coverage lineups, 1,334 had a running back or fullback and 446 had at least two. The usual game lineup reserves its last three slots for one receiver, one tight end and one edge defender. The game candidate allows healthy reserves from either side of the ball to compete for those three assignments, drawing from the club's depth chart and current workload.

## Paired game results

[Replay 47489005855](https://github.com/MPags02/sunday-personnel/actions/runs/47489005855) used the first 160 regular-season fixtures from each of six generated leagues. Both engines use the same seeds and fixtures. The control recorded 6,729 ordinary returns. The candidate recorded 6,662. The position values below are the average number of players on the kicking unit per return.

| Coverage personnel | Public main | Reserve competition | NFL 2025 |
| --- | ---: | ---: | ---: |
| Running backs or fullbacks | 0.00 | 1.05 | 0.87 |
| Wide receivers | 1.00 | 0.53 | 0.64 |
| Tight ends | 1.00 | 0.66 | 0.52 |
| Edge defenders | 1.00 | 0.70 | 0.51 |
| Linebackers | 3.00 | 3.06 | 3.53 |
| Safeties | 2.00 | 2.00 | 2.23 |
| Cornerbacks | 2.00 | 2.00 | 1.63 |
| Returns with at least one running back or fullback | 0.0% | 60.8% | 64.3% |
| Returns with at least two running backs or fullbacks | 0.0% | 33.4% | 21.5% |

The candidate reduced the difference across the three positions reported in #413. Its two sets of three leagues put a running back on 63.6% and 58.0% of returns. The share of units that carried multiple backs was higher than the NFL sample.

Under the current return model, average gain went from 25.88 to 25.00 yards and the 40-yard return rate from 4.2% to 3.1%. The direction held in both sets of three leagues. Claude's published #403 adds individual tackle credit to the existing returns. The kickoff lineup must be rechecked on that engine for primary tackles by position, average gain, long returns and the release benchmarks before the patch enters the queue.

All 26 focused tests passed, including the new two-reserve-back and fatigue case, the onside and safety restart checks, and both released pressure-reference suites. [Test log](https://github.com/MPags02/sunday-personnel/actions/runs/47489005855/job/145577202867).

## Credited tackles on the published #403 engine

[Replay 47490821787](https://github.com/MPags02/sunday-personnel/actions/runs/47490821787) applies Claude’s published #403 tackle-credit change on the same source and schedules. It attaches the primary and assist credits after the kick return’s yards have been determined. The replay verified that every ordinary return short of the end zone had a primary tackler from the charted coverage unit.

| Position | Primary stops, #403 | Primary stops, #403 with reserve competition | First recorded stops, NFL 2025 |
| --- | ---: | ---: | ---: |
| RB | 0.0% | 10.7% | 7.6% |
| WR | 12.6% | 4.8% | 5.5% |
| TE | 10.9% | 7.1% | 5.1% |
| EDGE | 5.1% | 6.9% | 4.8% |
| LB | 33.2% | 32.7% | 39.8% |
| CB | 15.6% | 15.7% | 14.3% |
| S | 20.8% | 20.6% | 20.1% |

The new lineups gave backs 710 primary stops and 201 assisted stops. Wide receiver and tight end primary stops both declined. The NFL grouping uses the weekly roster and the first kicking-team credit, so a player’s recorded role governs that comparison.

The shorter returns found in the earlier comparison persisted on this published version. Over 960 games per side, the average went from 25.88 to 25.00 yards, and 40-yard returns fell from 4.21% to 3.08%. [All 32 focused tests](https://github.com/MPags02/sunday-personnel/actions/runs/47490821787/job/145582904540), including both released pressure-reference suites, passed. The candidate stays out of the queue while a second [lineup replay](https://github.com/MPags02/sunday-personnel/actions/runs/47491351410) checks block-shedding fit and the benefit of mixing positions in those three jobs.

## Coverage with block-shedding and position variety

The [second lineup replay](https://github.com/MPags02/sunday-personnel/actions/runs/47491351410) keeps the same published #403 engine and six schedules. It grades pursuit and shedding blocks for the three flexible coverage assignments. The staff gives a second reserve from the same position a higher bar to clear while keeping the job open when he earns it.

| Measure | Published #403 | Original reserve competition | Mixed reserve jobs | NFL 2025 |
| --- | ---: | ---: | ---: | ---: |
| Returns with any RB/FB | 0.00% | 60.76% | 69.28% | 64.32% |
| Returns with two or more backs | 0.00% | 33.38% | 28.21% | 21.50% |
| Primary or first recorded stops by backs | 0.00% | 10.69% | 10.52% | 7.62% |
| Primary or first recorded stops by receivers | 12.60% | 4.79% | 5.65% | 5.53% |
| Primary or first recorded stops by tight ends | 10.86% | 7.12% | 7.20% | 5.15% |
| Mean return gain, yards | 25.88 | 25.00 | 25.02 | 25.95 |
| Returns of at least 40 yards | 4.21% | 3.08% | 3.04% | 4.19% |

The second evaluation lowered the share of lineups with multiple backs and moved wide receiver tackles closer to the NFL measure. Return length remained nearly the same as the first reserve lineup. The measured NFL comparison comes from all 2,076 ordinary returns after excluding the two listed onside plays. The #403 control was already near the NFL average and 40-yard rate on these schedules. Keep both reserve patches out of the release queue. The next change should retain the improvement in coverage personnel while measuring its effect on the returner’s opportunities in the same engine.

[All 32 focused checks](https://github.com/MPags02/sunday-personnel/actions/runs/47491351410/job/145584586208) passed on the second candidate, including both released pressure-reference suites.

## Incumbent competition by pursuit assignment

The next review opens the receiver and tight end pursuit assignments to reserve backs and keeps the edge in his usual lane. A back needs a clear improvement to replace the incumbent, especially in traffic or when another back already has a lane. Both replays use Claude's published #403 tackle credit on draft-clock release `f9edff61`. Each cohort includes 480 games per arm. The fresh cohort had separate league seeds. [Matched control](https://github.com/MPags02/sunday-personnel/actions/runs/47505176720/job/145627718297) · [Matched and fresh review](https://github.com/MPags02/sunday-personnel/actions/runs/47505892975).

| Measure | Matched control | Matched review | Fresh control | Fresh review |
| --- | ---: | ---: | ---: | ---: |
| Returns | 3466 | 3480 | 3609 | 3600 |
| Mean return yards | 25.95 | 25.41 | 25.57 | 25.27 |
| Returns of 40+ yards | 3.95% | 3.65% | 3.71% | 3.39% |
| Units with at least one back | 0.00% | 74.25% | 0.00% | 69.89% |
| Units with two backs | 0.00% | 25.60% | 0.00% | 27.67% |
| Primary stops by running backs | 0.00% | 12.03% | 0.00% | 11.41% |
| Primary stops by wide receivers | 12.16% | 6.00% | 12.59% | 5.61% |
| Primary stops by tight ends | 11.32% | 6.38% | 9.59% | 6.25% |

The 2025 reference put a back on 64.32% of complete units and at least two on 21.50%. First recorded stops were 7.62% backs, 5.53% receivers and 5.15% tight ends. The new method brings receiver and tight-end tackles closer to that mix. It still uses backs more often and reduces mean gain by 0.30 yards in the fresh games. Validate the lineup against the actual #403 release before the Mac review.
