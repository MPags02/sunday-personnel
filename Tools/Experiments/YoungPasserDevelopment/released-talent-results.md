# Passer development and carryover after the released talent refit (#390, #389)

The [public-engine replay](https://github.com/MPags02/sunday-personnel/actions/runs/47652104836) ran the same six nine-season careers on `387877a2` after the talent refit shipped. All 54 schedules contained 272 regular-season games, for 14,688 games. The age comparison requires 200 attempts in each of two consecutive seasons and uses age in the second season. The spread and rookie measures use the 48 seasons after each career's first year. The older engine controls are `6f214b46` for the historical talent study and `0204941e` for the injury-era carryover check. Several changes shipped between these controls and the new release, and the set of qualifying quarterbacks changed. [Historical development](https://github.com/MPags02/sunday-personnel/blob/869add959414d3deaa7c09a6377c639bfd4df4e2/Tools/Experiments/YoungPasserDevelopment/results.md) · [Injury-era carryover](https://github.com/MPags02/sunday-personnel/blob/6679f6a618b2dced616d874b1c790848adfd4993/Tools/Experiments/YoungPasserDevelopment/carryover-results.md)

| Measure | Historical public | Current public | NFL reference |
| --- | ---: | ---: | ---: |
| Age 22–24 adjacent ANY/A change | +0.499 (194 pairs) | +0.553 (80) | +0.195 (91), 2001–24 |
| Same-club age 22–24 ANY/A change | +0.453 (186 pairs) | +0.543 (78) | — |
| Annual overall gain among age 22–24 passers opening at 78+, including in-season changes | +3.32 (290) | +2.62 (93) | — |
| Rookies reaching 200 attempts per league season | 1.81 | 1.35 | 3.75, 2021–24 |
| Rookie ANY/A, among qualifiers | 5.63 | 4.20 | 5.21, 2021–24 |
| Veteran ANY/A, among qualifiers | 6.88 | 5.76 | 6.16, 2021–24 |
| Round-one quarterbacks topping Week 1 depth | 78 of 119 | 35 of 96 | — |
| Round-one quarterbacks reaching 200 attempts | 60 of 119 | 34 of 96 | — |

The [historical opening-depth check](https://github.com/MPags02/sunday-personnel/blob/f2613bcada66e8947841e8ebde8b875bc452c05b/Tools/Experiments/YoungPasserDevelopment/draft-opening-results.md) supplies the older depth counts. At 100 attempts in both years, the later age 22–24 gain is +0.560 over 108 pairs. At 350 attempts, it is +0.429 over 61 pairs. All six current career averages at the 200-attempt cutoff are positive. The lower observed rating gain accompanies fewer young qualifiers and a wider rookie-to-veteran performance gap of 1.57 versus 1.26 ANY/A. Rookie field time and the selected cohort remain direct inputs to post-release comparisons.

| Measure | Historical public | Injury-era public | Current public | NFL reference |
| --- | ---: | ---: | ---: | ---: |
| Completion-rate SD, percentage points | 5.84 | 5.90 | 5.68 | 3.61, 2021–24 |
| Sack-rate SD, percentage points | 2.33 | — | 3.57 | 2.21, 2021–24 |
| ANY/A SD | 1.38 | 1.35 | 1.36 | 1.12, 2021–24 |
| Adjacent ANY/A correlation, all qualifying pairs | 0.542 (1,213) | 0.566 (1,222) | 0.606 (1,156) | 0.373 (563), 2001–24 |
| Adjacent ANY/A correlation, same club | 0.600 (987) | 0.624 (985) | 0.640 (1,054) | 0.403 (496), 2001–24 |
| Adjacent ANY/A correlation, changed club | 0.265 (225) | — | 0.210 (98) | −0.021 (67), 2001–24 |

Completion rates are still more dispersed in the simulation, and persistence remains concentrated among passers who stay with one club. The current qualifiers include fewer transfers, so the pooled correlation reflects their changing mix. Keep the opportunity and carryover audits open. A future controlled replay can distinguish the effects of pressure and sacks, club continuity and rookie selection once the relevant quarterback and coaching revisions are comparable. [Issue #390](https://github.com/MPags02/sunday-personnel/issues/390) · [Issue #389](https://github.com/MPags02/sunday-personnel/issues/389)
