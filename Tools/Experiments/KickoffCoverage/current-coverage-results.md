# Kickoff coverage with the current return penalties

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47914232099) used six opening-roster league schedules for 960 games per engine, with a bitwise repeat of one 160-game league per engine. The control tree matches released d4230fb2. The candidate c9aa3003 adds the existing reserve-back coverage assignments. The [31 focused checks](https://github.com/MPags02/sunday-personnel/actions/runs/47914232099/job/146959626528) passed, including the existing pressure, onside-kick and safety-kick checks.

| Cohort and lineup | Returned kicks | At least one back | At least two backs | WR slots | TE slots | Credited YPR | Unflagged YPR | Unflagged 40+ | Accepted flags |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Matched control | 3,113 | 0.0% | 0.0% | 1.00 | 1.00 | 25.22 | 25.99 | 128 / 2,904 (4.41%) | 209 |
| Matched candidate | 3,103 | 74.5% | 27.1% | 0.43 | 0.56 | 24.69 | 25.46 | 110 / 2,887 (3.81%) | 216 |
| Held-out control | 3,076 | 0.0% | 0.0% | 1.00 | 1.00 | 25.16 | 25.93 | 133 / 2,865 (4.64%) | 211 |
| Held-out candidate | 3,111 | 68.4% | 24.1% | 0.52 | 0.56 | 24.56 | 25.41 | 110 / 2,877 (3.82%) | 234 |

The lineup changes bring backs into both cohorts and reduce receiver and tight end assignments. Unflagged returns average 0.53 fewer yards in the matched cohort and 0.52 fewer in the held-out cohort. Unflagged gains of at least 40 yards fall by 0.60 and 0.82 percentage points. Accepted return flags rise from 6.71% to 6.96% and from 6.86% to 7.52%.

The [per-seed records](current-coverage-results.json) reconcile all 11 slots per lineup and the split of flagged and unflagged returns. These two engine trees predate the individual tackle credit in #403, so this result covers assigned personnel and return length. Keep the lineup review outside the queue until the current #403 implementation can be tested for credited stops by position and return length together.
