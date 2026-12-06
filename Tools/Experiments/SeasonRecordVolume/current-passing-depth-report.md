# Passing and receiving record leaders on the released engine (#436)

The released engine at [7bf03af7](https://github.com/MPags02/sunday-personnel/commit/7bf03af71711d07eb23af7311cf1fb707b077838) played 4,352 regular-season games across four seeds and four seasons per seed. Each gamebook partition reconciled with its official season totals. The NFL comparison covers the 2021–25 regular seasons. Play-by-play reconciled with every selected NFL leader's totals. At league level, one pass attempt in 2025 and 41–178 receiving yards per season lack matching play-by-play attribution. Depth shares below use credited targets for receivers and all credited attempts for passers. All selected leaders' completions had a recorded target depth. The league had one NFL completion without recorded depth. [Engine run](https://github.com/MPags02/sunday-personnel/actions/runs/47588223897) · [NFL run](https://github.com/MPags02/sunday-personnel/actions/runs/47588760336) · [nflverse play-by-play data dictionary](https://nflreadr.nflverse.com/articles/dictionary_pbp.html)

| Median season leader | Released engine | NFL 2021–25 |
| --- | ---: | ---: |
| Passing yards | 4,430 | 4,918 |
| Passing-yard leader attempts | 571.5 | 648 |
| Receptions | 125.5 | 129 |
| Reception leader targets | 173 | 181 |
| Receiving yards | 1,511.5 | 1,799 |
| Receiving-yard leader targets | 180.5 | 175 |

The 16 engine seasons produced zero passing-yard record crossings, three reception crossings and two receiving-yard crossings. Four league seasons had at least one of the three records broken. The maxima were 5,211 passing yards, 160 receptions and 2,041 receiving yards. This is the first four seasons of each seed from the original 16-season careers. The short sample measures the current tail with limited precision. Field goals are outside this film comparison. [Original issue](https://github.com/MPags02/sunday-personnel/issues/436)

| Depth results pooled across season leaders | Released engine | NFL 2021–25 |
| --- | ---: | ---: |
| Passing-yard leaders’ yards per attempt, all depths | 7.78 | 7.81 |
| Passing-yard leaders’ attempts aimed 0–9 yards downfield | 61.51% | 51.10% |
| Passing-yard leaders’ yards per attempt in that band | 7.21 | 5.84 |
| Passing-yard leaders’ yards after catch per attempt in that band | 4.06 | 2.92 |
| Reception leaders’ targets in that band | 76.67% | 51.06% |
| Receiving-yard leaders’ targets in that band | 66.90% | 44.57% |
| Receiving-yard leaders’ targets 10–19 yards downfield | 13.07% | 27.49% |

The passing leaders get a larger share of their production from throws 0–9 yards downfield. In that band, yards after the catch account for 1.14 of the 1.37 additional yards per attempt. Less volume and lower yardage in the 10–19 band offset that gain. Reception leaders also concentrate more of their targets at short depths, while receiving-yard leaders lack intermediate and deep production. These comparisons keep the play-calling and receiving changes on their existing tracks. The full-length comparison continues below.

## Sixteen seasons per career

The [full-length hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47589425524) ran 17,408 regular-season games on the same shared-engine revision and seeds. Each career ran for 16 seasons. Every passing and receiving profile in the opening four seasons matched the short run exactly. These four career trajectories share a seed set with the [original issue audit](https://github.com/MPags02/sunday-personnel/issues/436).

| Category | Original seasons above the record, out of 64 | Replayed seasons above the record, out of 64 | Replayed player-seasons above the record | Median season leader |
| --- | ---: | ---: | ---: | ---: |
| Passing yards | 22 | 1 | 1 | 4,654 |
| Receptions | 17 | 10 | 12 | 130 |
| Receiving yards | 21 | 4 | 4 | 1,574.5 |
| Field goals made | 21 | 8 | 9 | 40 |

The total dropped from 81 category-season crossings to 23, or from 1.27 to 0.36 per league-season. The replay still had 18 distinct league seasons with at least one crossing. Passing and receiving accounted for 12 distinct seasons, including four in ages 1–4 and five in ages 13–16.

One of the four careers accounted for eight of the 12 reception crossings. Its highest-volume receiver reached 190 catches on 254 targets, 205 of them from 0–9 air yards. Across the ten seasons that exceeded the receptions record, the receptions leader had 190–254 targets and 135–205 targets at 0–9 yards. This concentrates the remaining reception concern in high short-target volume. The four careers offer limited evidence for extrapolating the long-run record frequency.

The median made-field-goal leader made 40 on 45.5 attempts, compared with 40 makes and 43 attempts in the earlier [modern NFL comparison](https://github.com/MPags02/sunday-personnel/blob/dd0f9cafa6a86d3e0f6e9c1842f72a76f54853f6/Tools/Experiments/SeasonRecordVolume/README.md). The field-goal tail still merits checking after [the #402 release candidate](https://github.com/MPags02/sunday-personnel/issues/402). The measured receiving tail also gives the [#358 workload change](https://github.com/MPags02/sunday-personnel/issues/358) a concrete follow-up denominator.
