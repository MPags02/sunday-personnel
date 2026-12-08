# Annual Hall of Fame vote on a synthetic 8,000-player archive

All 15 pairs produced identical votes. Eligibility read 3,000 filed histories in both arms. Historical honor reads fell from 56,000 to 32,000. The timed vote includes both passes.

| Measurement | Released | Candidate | Paired median change |
| --- | ---: | ---: | ---: |
| Full vote (ms) | 11517.900 | 6807.879 | -4944.713 |
| Process peak RSS (MiB) | 98.516 | 72.250 | -26.266 |

[Hosted Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/48013758145) compared the eligibility-only control `93062746` with the ordered-player-ID review `23ecf79a` on the established synthetic archive. Artifact SHA-256 was `e65da3151fad6f3d089e8308f8b7592275370aed01c41769102f9bd3b8098cc7`.

The candidate sorts player IDs before gathering full lines and reads snap counts lazily. The 15 paired votes retained identical full ballots. The paired medians improved by 4.945 seconds and 26.266 MiB of process peak RSS. The existing eligibility-only engine batch stays available. The lower-memory ballot change awaits compatibility review and the Mac release checks.
