# Shared Record Book scan timings on Apple Silicon (#443)

The [Apple job](https://github.com/MPags02/sunday-personnel/actions/runs/47692921525/job/146223161049) type-checked the iPhone app and matched the IDs, names, positions and record values of 78 legacy queries. It also matched all 18 queries on a version-8 season-30 career in each of five alternating pairs. The focused core job passed all 20 cases, including the unchanged pressure references. [Core results](https://github.com/MPags02/sunday-personnel/actions/runs/47692921525/job/146219284342)

The timed categories were passing yards, receiving yards and tackles. The three-category workload includes the first result. Career follows Single season and can reuse the season pass. These measurements cover the readers on one hosted Mac and one long-career save. They exclude SwiftUI rendering and the separate team summary.

| Scope | Span | Workload | Original median (s) | Shared median (s) | Paired change (s) | Faster pairs |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| League | Single season | First result | 4.460 | 4.486 | +0.178 | 1/5 |
| League | Single season | Three categories | 13.409 | 4.486 | -8.621 | 5/5 |
| League | Career | First result | 4.829 | <0.001 | -4.829 | 5/5 |
| League | Career | Three categories | 13.459 | <0.001 | -13.459 | 5/5 |
| League | Single game | First result | 5.884 | 5.745 | -0.072 | 3/5 |
| League | Single game | Three categories | 17.162 | 5.745 | -11.098 | 5/5 |
| Club | Single season | First result | 4.967 | 4.645 | +0.432 | 2/5 |
| Club | Single season | Three categories | 14.521 | 4.645 | -9.449 | 5/5 |
| Club | Career | First result | 4.614 | <0.001 | -4.614 | 5/5 |
| Club | Career | Three categories | 15.040 | <0.001 | -15.040 | 5/5 |
| Club | Single game | First result | 5.761 | 1.325 | -4.351 | 5/5 |
| Club | Single game | Three categories | 17.176 | 1.325 | -15.743 | 5/5 |

The shared reader completed the three-category workload faster in every pair for every scope and span. The initial Single season result took a paired median of 0.178 seconds longer for the league and 0.432 seconds longer for a club. The exercised Career rows became available immediately after the Single season pass. Club Single game first results were 4.351 seconds faster at the paired median.

Keep the [shared scan](https://github.com/MPags02/sunday-personnel/commit/ebaf0c4dfd37b2c9b307decfd77fe6136dcbd561) behind the packed archive in the release sequence. The film archive and award readers can release independently.
