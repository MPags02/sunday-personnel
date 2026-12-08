# Confirmed import memory at season 30

The import review reduced the app's sampled peak resident memory during launch and import from **907.0 to 673.1 MiB** on the same season-30 career. That is **233.9 MiB less**, about **25.8%**. The phase took **22.123 seconds** on public main and **15.915 seconds** with the review. Both iPhone walkthroughs passed and reopened the saved career. [Paired iPhone Simulator run](https://github.com/MPags02/sunday-personnel/actions/runs/47983102820/job/147196934394)

The two arms used the same hosted Apple Silicon iPhone 17 Pro Simulator and the same fixture bytes. The released arm ran first, and the app was uninstalled before the candidate ran. The measured change retains the already validated import archive for the first write and uses the imported career for the fixture launch. The sample covers one walkthrough per arm. [Released revision](https://github.com/MPags02/sunday-personnel/commit/26b041c2f26ea7e7faf2d0eb7f3713ee159b0535) · [Import review](https://github.com/MPags02/sunday-personnel/commit/ab7ba8c4729a7a2d3b0a7edd50b25771b7135329)

| Phase | Released peak RSS | Candidate peak RSS | Change | Released time | Candidate time |
| --- | ---: | ---: | ---: | ---: | ---: |
| Launch and import | 907.0 MiB | 673.1 MiB | -233.9 MiB | 22.123 s | 15.915 s |
| Film after import | 726.0 MiB | 614.8 MiB | -111.2 MiB | 32.091 s | 26.258 s |
| Advance and save | 645.9 MiB | 596.8 MiB | -49.0 MiB | 10.213 s | 8.422 s |
| Relaunch to the saved shelf | 305.9 MiB | 312.1 MiB | +6.1 MiB | 6.690 s | 5.589 s |
| Reopen the saved career | 707.6 MiB | 702.2 MiB | -5.4 MiB | 8.548 s | 7.330 s |
| Film after reopening | 608.3 MiB | 629.6 MiB | +21.3 MiB | 33.239 s | 26.009 s |

Advance and save also used less peak memory in this pair. Film after reopening rose 21.3 MiB in the candidate arm. Peaks use samples from the app process, taken approximately every 100 ms inside the test's clock markers. The raw trace check confirmed a separate app process after relaunch and reproduced every hosted phase value. [Measured phase data](confirmed-import-memory-results.json)
