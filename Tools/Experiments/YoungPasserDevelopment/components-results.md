# What changes in young passers' ANY/A (#390)

The [released replay](https://github.com/MPags02/sunday-personnel/actions/runs/47652104836) and [historical control](https://github.com/MPags02/sunday-personnel/actions/runs/47515156175) each contain 54 matched calendar seasons and 14,688 games. The calculation reproduces the previous age and attempts filters and the 2001–24 and 2011–24 NFL samples from the existing comparison. Each pair has at least 200 attempts in both seasons and a destination age of 22–24. The reported deltas average each qualifying passer-year pair equally. [Released talent comparison](released-talent-results.md)

| Contribution to next year's ANY/A | Historical game (194 pairs) | Released game (80) | NFL 2001–24 (91) | NFL 2011–24 (71) |
| --- | ---: | ---: | ---: | ---: |
| Completions per attempt | +0.185 | +0.193 | +0.145 | +0.146 |
| Yards per completion | +0.046 | +0.051 | −0.052 | +0.012 |
| Touchdowns per attempt | +0.073 | +0.063 | +0.019 | +0.027 |
| Interceptions per attempt | +0.080 | +0.098 | +0.046 | +0.041 |
| Sacks reducing the share of dropbacks that were throws | +0.057 | +0.064 | +0.008 | +0.008 |
| Sack yardage lost per dropback | +0.058 | +0.083 | +0.029 | +0.031 |
| **Total** | **+0.499** | **+0.553** | **+0.195** | **+0.265** |

The sack terms together account for +0.147 of the gain on the released engine and +0.040 in the modern NFL cohort. The 0.107 difference is the largest component of the 0.288 aggregate gap with that cohort. Yards per completion explain another 0.040 of the difference against the modern comparison and 0.104 against the full NFL period. The sack terms measure the denominator and yardage directly. They cannot separate changes in pressure exposure, the quarterback's response to pressure, play selection, or protection.

| Starting point before the gain | Released game, pairs and mean | NFL 2011–24, pairs and mean |
| --- | ---: | ---: |
| After the rookie season | 11, +0.817 [+0.493, +1.344] | 37, +0.588 [+0.144, +1.080] |
| After a non-rookie season | 69, +0.510 [+0.366, +0.670] | 34, −0.087 [−0.435, +0.298] |
| Opened both seasons as QB1 for the same club | 63, +0.475 [+0.399, +0.592] | — |

Brackets show 95% intervals from 6,000 resamples of whole simulated careers or individual NFL passers. The simulated rookies are members of that season's draft class. The NFL class uses the provider's rookie season. The NFL regular-season totals do not report Week 1 depth. In the historical game, players after a non-rookie season gained +0.514 across 161 pairs. Current same-club opening starters gained +0.150 from the two sack terms. The game also records gains of +0.560 at the 100-attempt cutoff and +0.428 at the 350-attempt cutoff. Age alone does not explain which players are in the different study groups.

For the yardage term the calculation divides changes among completion rate, yards per completion and the share of dropbacks that were attempts. For the touchdown and interception terms it divides changes between their rates and the share of dropbacks that were attempts. Each division averages the marginal change across all replacement orders, and the six contributions reconcile to ANY/A for every pair. Run [components.py](components.py) with the three released and three historical JSONL artifacts, the existing `nfl-results.json` reference, and `PYTHONPATH=Tools`.
