# Hosted iPhone split verification

Both hosted jobs passed on the released layout and verified their result bundles. Their disjoint manifests account for all 36 ordinary tests. Both ran within the 75-minute job limit.

| Group | Tests | Test execution | Time on runner | Remaining job time | Wait for runner |
| --- | ---: | ---: | ---: | ---: | ---: |
| First | 18 | 24m 17s | 44m 51s | 30m 09s | 1h 18m 27s |
| Second | 18 | 32m 17s | 1h 5m 23s | 9m 37s | 2h 5m 58s |

The full run took 3h 11m 21s from dispatch through the last job. The result proves the hosted jobs fit the execution limit. The separate single-runner trial will measure the effect of sharing simulator setup and the build.

The current-main release review copies the two tested CI files byte for byte and selects the same 36 tests. The redesign preview selects 39 ordinary tests and retains its five manual tap-through cases and the separate accessibility and large screenshot dispatch modes. The redesign’s native suite is a separate test result.

[First job](https://github.com/MPags02/sunday-personnel/actions/runs/47976252892/job/147174233462) · [Second job](https://github.com/MPags02/sunday-personnel/actions/runs/47976252892/job/147174233860)
