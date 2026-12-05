# Realized player potential

The career replay records the potential ranges each club sees before its drafted players' seasons. Each arm runs eight seasons from four fixed league seeds and tracks seven draft classes. It visits opening day, the end of the season and the point after annual development. Each score uses the highest later rostered overall observed from the forecast onward. Reports count attrition and identify the comparable subset of athletes who reach age 27 on a roster within the eight-year window. Current grades are known to the employing club and come from the scout for a separate club. Neither estimate reads future playing time.

The released arm is public `12fa665a`. The second arm includes Claude's existing #251 talent and aging work and #331 coaching reach. The injury and other later engine changes will need a fresh comparison before release. [Career replay](https://github.com/MPags02/sunday-personnel/actions/runs/47497660084)

The candidates use the existing annual learning rate to estimate how much current headroom a player can use before his position's decline age. One uses league-typical game work and two use preseason depth, prior recorded work and coaching. The score compares observed peak, mean forecast error, interval width and the fraction of peaks inside, below and above the range. Seeds 42511 and 42513 on the released engine supply the interval offsets. Seeds 42517 and 42519 remain reserved for evaluation, and the coaching-reach arm tests transfer across the two engines. The control uses the actual in-game range.

The [source preview](https://github.com/MPags02/sunday-personnel/commit/fbdd3d8837f0fb76f0a65878a0fb93eb70f17e68) updates the visible projection and keeps the existing draft valuation's developmental-upside read. The initial focused tests passed on both engines. The calibrated preview uses the contextual model and the error bands below.

## Held-out results

These are rookie preseason forecasts for players observed on a roster at age 27 or later. Peak is the best later rostered overall seen during the eight-year replay. The last few draft classes and players with shorter careers contribute fewer observable peaks. The eight-year horizon leaves later peaks unobserved.

| Engine and observer | Rookie forecasts | Peak in range | Peak below range | Midpoint absolute error | Average range width |
| --- | ---: | ---: | ---: | ---: | ---: |
| Released, owning club | 708 | 38.7% → 64.8% | 60.6% → 14.7% | 4.56 → 2.22 | 5.20 → 3.86 |
| Released, other club | 708 | 46.6% → 56.8% | 47.5% → 21.8% | 5.14 → 3.70 | 7.39 → 6.27 |
| #331 projection, owning club | 629 | 48.6% → 75.0% | 50.1% → 13.0% | 3.54 → 1.77 | 5.22 → 3.86 |
| #331 projection, other club | 629 | 50.7% → 59.1% | 41.5% → 23.2% | 4.48 → 3.48 | 7.19 → 6.14 |

The workload and coaching model had the lowest midpoint error among the tested alternatives for owning clubs. Its rookie coverage improved with narrower ranges. On the same held-out players, 20.5% on the released engine and 11.9% on the projection surpassed the revised owning-club interval. For all eligible forecast years, owning-club coverage rose from 49.4% to 84.9% on the released engine and from 59.5% to 89.4% on the projection.

The calibrated view uses the 15th and 85th percentile residuals computed on the two released training careers. The rounded bounds are −1.89 and +1.01 overall points for the owning club, and −2.75 and +2.67 for another observer. The interval is rounded outward, clipped at 99 and starts at or above the observing club's current grade. [Calibrated production preview](https://github.com/MPags02/sunday-personnel/commit/eab6d51fdace165ed1d8cb0825155436762bb6eb)

The [exact-output replay](https://github.com/MPags02/sunday-personnel/actions/runs/47498509288) uses an untouched seed and compares the two ranges on the same athletes and development paths. It runs the latest released injury model and repeats the check with the existing #331 proposal layered in. The career replay and focused test checks passed on both engines.

## Exact in-game validation

The unused seed 42523 produced 348 eligible rookie reads on the published injury engine and 310 on the #331 projection. Both interval calculations were evaluated against the same future results within each engine.

| Engine and observer | Rookie forecasts | Peak in range | Midpoint absolute error | Average range width |
| --- | ---: | ---: | ---: | ---: |
| Current released engine, owning club | 348 | 43.1% → 65.2% | 4.38 → 2.26 | 5.84 → 3.86 |
| Current released engine, other club | 348 | 53.2% → 54.6% | 4.76 → 3.88 | 7.98 → 6.26 |
| #331 projection, owning club | 310 | 59.4% → 71.3% | 3.06 → 1.81 | 5.77 → 3.82 |
| #331 projection, other club | 310 | 54.8% → 54.2% | 4.29 → 3.68 | 7.74 → 6.16 |

The projected engine's other-club rookie ranges covered 0.6 percentage points fewer peaks with 1.58 fewer points of width and 0.61 points less midpoint error. The current release showed a 29.2-point coverage gain across all eligible player-seasons for owning clubs. Focused checks passed 21 cases on the released engine and 25 on the coaching-reach projection. The release review uses the exact checked source tree on public `b665a471`. [Exact replay and test results](https://github.com/MPags02/sunday-personnel/actions/runs/47498509288) · [Release review](https://github.com/MPags02/sunday-personnel/commit/4b424d7a77d2e1775f22295632266bf0c8a7b08f)
