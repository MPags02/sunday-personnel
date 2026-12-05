# Kicker replacements with a deeper opening market

The [combined candidate replay](https://github.com/MPags02/sunday-personnel/actions/runs/47486977058) adds eight available placekickers when a career's first market is created. That expands each tested league from five to thirteen. The additional kickers use the same age and talent ranges as the usual free agents and a separate random stream. The existing players, draft and career random stream keep their starting values. Existing saves with a market already on file keep their free agents. The bid priority review applies during scheduled roster reviews in new and existing careers.

Each arm covers eight leagues over three seasons with 6,528 games per arm. The comparison uses the same matched and held-out seeds as the [priority-only review](priority-report.md). The #251 columns project the proposed talent and aging changes onto the same released source.

| Measure | Public | Public + priority | Public + priority and supply | #251 | #251 + priority | #251 + priority and supply |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| First year, weak-starter clubs with a kicker bid | 8 | 42 | 50 | 11 | 61 | 71 |
| First year, opening starter replaced with a new signing | 5 | 16 | 23 | 5 | 18 | 30 |
| First year, starters below technique 65 after Week 1 | 63 | 53 | 45 | 87 | 74 | 64 |
| Three seasons, starters below 65 after Week 13 | 103 | 108 | 98 | 168 | 176 | 148 |
| Held-out leagues, three seasons below 65 after Week 13 | 66 | 62 | 56 | 98 | 100 | 87 |
| Actual field-goal makes, 30–39 yards | 93.70% | 94.00% | 94.21% | 92.66% | 92.76% | 93.26% |
| Expected makes, 30–39 yards | 93.91% | 93.79% | 93.84% | 92.87% | 92.98% | 93.08% |
| Actual field-goal makes, 50–59 yards | 70.95% | 71.25% | 71.40% | 68.59% | 68.26% | 68.84% |
| Expected makes, 50–59 yards | 70.92% | 70.85% | 71.24% | 67.70% | 67.64% | 68.25% |

On current main, all 23 new signings improved the original starter's average actual make probability by at least four percentage points across 35, 45 and 55 yards. On #251 that held for 28 of 30 signings. The three Week 13 counts improved in the held-out leagues in both engines. The matched cohorts were mixed. The public group had 42 late weak starters compared with 37 on its control, and the #251 group had 61 compared with 70. The two targeted distance bands improved slightly in actual makes. Weak kickers still start, and the public 30–39 expected rate moved down 0.07 percentage points despite the rise in actual makes.

All 29 focused market and released pressure-reference tests passed on the exact combined candidate. [Test log](https://github.com/MPags02/sunday-personnel/actions/runs/47486977058/job/145570770593).
