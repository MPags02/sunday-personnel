# Hosted iPhone split verification

Both hosted jobs passed on the released layout and verified their result bundles. Their disjoint manifests account for all 36 ordinary tests. Both ran within the 75-minute job limit.

| Group | Tests | Test execution | Time on runner | Remaining job time | Wait for runner |
| --- | ---: | ---: | ---: | ---: | ---: |
| First | 18 | 24m 17s | 44m 51s | 30m 09s | 1h 18m 27s |
| Second | 18 | 32m 17s | 1h 5m 23s | 9m 37s | 2h 5m 58s |

The full run took 3h 11m 21s from dispatch through the last job. The result proves the hosted jobs fit the execution limit. The single-runner trial was cancelled at the configured deadline. Use two hosted jobs.

The current-main release review copies the two tested CI files byte for byte and selects the same 36 tests. The redesign preview selects 39 ordinary tests and retains its five manual tap-through cases and the separate accessibility and large screenshot dispatch modes. The redesign’s native suite is a separate test result.

[First job](https://github.com/MPags02/sunday-personnel/actions/runs/47976252892/job/147174233462) · [Second job](https://github.com/MPags02/sunday-personnel/actions/runs/47976252892/job/147174233860)

## Single-runner result

The single-runner experiment used the same 36 cases and the same app and test sources as the successful two-job run. Its two manifests match the passing job logs exactly.

| Stage | Elapsed |
| --- | ---: |
| Setup and both simulator boots | 9m 41s |
| Shared build | 43m 46s |
| Setup and build combined | 53m 27s |
| Time remaining under the configured cap at the end of the build | 21m 33s |

GitHub cancelled the test step at the 75-minute limit. The partial artifact contains both manifests and the setup and build timings. It has neither completed shard timings nor coverage reports. Separate runners remain the verified configuration.
[Single-runner job](https://github.com/MPags02/sunday-personnel/actions/runs/47994963625/job/147235992412)

The latest redesign preview preserves both CI files byte for byte and keeps the same 39 ordinary tests and five manual tap-throughs. This preview passed Swift parsing, workflow syntax and selector checks. It awaits the native redesign suite.
[Redesign preview](https://github.com/MPags02/sunday-personnel/commit/95c75d40262920b10ac7c8c594d8e625b7fa4096)

Verified timing artifact 16143087198, ZIP SHA-256 11785a721f6ccad5c22c53dac52d31c6c3ea476076fefe60046903af0c345236.
