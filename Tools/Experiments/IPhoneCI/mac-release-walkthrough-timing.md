# Balance the two Mac iPhone groups using the walkthrough timings

The Mac release scheduler gives every method without a timing entry 60 seconds. Five walkthroughs use that default even though their observed median durations range from 7:40 to 17:25. The existing scheduler treats those five as peers of one-minute tests and puts three on the slower simulator group.

[The timing patch](mac-release-walkthrough-weights.patch) adds the five observed median durations to the existing weights. The two simulators are both iPhone 17 Pro on iOS 26.5. The patch uses the release runner's existing longest-first scheduler and its exact selector list.

| Recorded Mac gate | XCTest cases | Observed group minutes | Rescheduled group minutes | Reduction in longer group |
| --- | ---: | ---: | ---: | ---: |
| Build 6, b224c | 47 | 48.51 / 64.62 | 57.04 / 56.09 | 7.58 min |
| Rush timing, b225a | 47 | 48.55 / 64.56 | 57.07 / 56.04 | 7.49 min |
| Confirmations and feedback, b227 | 47 | 48.63 / 67.27 | 58.46 / 57.44 | 8.81 min |
| Office to-do rows, b225 | 47 | 48.79 / 67.28 | 58.76 / 57.31 | 8.52 min |
| Office and Delete Career, b226b, held out | 48 | 54.67 / 78.44 | 66.44 / 66.67 | 11.77 min |

The estimates sum each run's observed XCTest method durations using the proposed groups. The four earlier runs supplied the median weights. Holding each of them out in turn reduced its estimated longer group by 3.57 to 8.30 minutes. The higher-load Office run was kept out of the timing calculation. Its first-pass totals include the failed disclosure test's observed duration. Build time, simulator startup, and the targeted retry are outside the estimates. A live run will measure actual elapsed time after reassignment.

The patch applied cleanly to a copy of the release script with SHA-256 `537b90fb68951d2e43ad7cc1b18b16975097b64401bd9f34e8278f2506abee40`. The patched copy passed `zsh -n`. Executing just the scheduler block reproduced the recorded group lists with the current weights. With the proposed weights, each of the five complete inventories and three selected-test inventories retains every selector exactly once.

The patch is ready for the Mac release lead to review against the live `run-ui.sh`. It operates within the existing Mac release path and has no app deployment dependency.
