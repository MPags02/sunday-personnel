# Stress test of in-season kicker priority

The [paired replay](https://github.com/MPags02/sunday-personnel/actions/runs/47486279267) includes eight leagues over three seasons, or 6,528 games for each of four revisions. The underlying field-goal rules are identical. The candidate adds credit for an affordable one-for-one improvement that gains at least four percentage points in the club's average forecast at 35, 45 and 55 yards. It gives a qualifying bid weight for about two three-point attempts per game. It preserves the ordinary ranking when another starting position is short a healthy player or has a starter out for two or more weeks.

| Measure | Public | Public + priority | #251 projection | #251 + priority |
| --- | ---: | ---: | ---: | ---: |
| First-season opening starters below technique 65 | 68 | 68 | 91 | 91 |
| First season, below 65 after Week 1 | 63 | 53 | 87 | 74 |
| First season, below 65 after Week 13 | 59 | 56 | 80 | 87 |
| All three seasons, below 65 after Week 13 | 103 | 108 | 168 | 176 |
| Actual field-goal makes, 30–39 yards | 93.70% | 94.00% | 92.66% | 92.76% |
| Expected makes, 30–39 yards | 93.91% | 93.79% | 92.87% | 92.98% |
| Actual field-goal makes, 50–59 yards | 70.95% | 71.25% | 68.59% | 68.26% |
| Expected makes, 50–59 yards | 70.92% | 70.85% | 67.70% | 67.64% |

Priority alone improved Week 1 in both engines. By the Week 13 snapshots, the three-season count of weak starters increased from 103 to 108 on the public engine and from 168 to 176 with the talent projection. Actual field-goal rates across the three seasons moved by less than four-tenths of a percentage point in either target band. Expected rates moved by about 0.12 percentage points at most. Hold this version from the release queue while testing the market-supply constraint.

All 29 targeted tests passed, including conditional signings, protection of an injured starter's role, open-roster reviews, scouting reads, upgrade choices and the released pressure references. [Test log](https://github.com/MPags02/sunday-personnel/actions/runs/47486279267/job/145568562778).

## Week 1 offers and later starter changes

The [opening audit](https://github.com/MPags02/sunday-personnel/actions/runs/47486817758) reconciles bids and actual replacements of weak starters. All four versions began with five free-agent kickers per league. The same-position-only bids were unchanged. The overall review was more likely to retain one of those bids with the priority change.

| First-season measure | Public | Public + priority | #251 projection | #251 + priority |
| --- | ---: | ---: | ---: | ---: |
| Weak-starter clubs with a kicker bid in the full market | 8 | 42 | 11 | 61 |
| Replaced their opening kicker with a signing | 5 | 16 | 5 | 18 |
| Bid for a kicker and signed none | 3 | 26 | 6 | 43 |
| Week 1 starter at or above 65 replaced in the lineup by a Week 13 starter below 65 | 7 | 5 | 5 | 14 |
| Week 1 starter below 65 still starting below 65 after Week 13 | 46 | 46 | 57 | 59 |

Every newcomer in the reported Week 1 to 13 switches from at least 65 to below 65 had a lower forecast across 35, 45 and 55 yards from both the staff and actual ratings at those snapshots. The snapshots show the change in the lineup. The intervening injuries and transactions still need to be traced before attributing those changes to a particular signing rule.
