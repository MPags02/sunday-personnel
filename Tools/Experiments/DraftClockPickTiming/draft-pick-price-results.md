# Draft-clock pick-price timing

The prepared price calculation saved about 17 ms across 32 repeated price batches. The complete season-30 draft path did not get faster, so keep the candidate out of the Mac queue.

The two builds opened the same early and late seed-64511 draft checkpoints and produced identical complete drafts and exact price bit patterns. Both focused core checks passed, including both unchanged pressure reference suites. [Hosted core and Apple runs](https://github.com/MPags02/sunday-personnel/actions/runs/47917952440).

| Season | Workload | Released median | Candidate median | Paired median change | Faster pairs |
| ---: | --- | ---: | ---: | ---: | ---: |
| 1 | 32 price batches | 0.018 s | 0.002 s | -16.4 ms | 4/4 |
| 1 | all GM turns | 0.454 s | 0.408 s | -54.3 ms | 4/4 |
| 30 | 32 price batches | 0.019 s | 0.002 s | -17.2 ms | 6/6 |
| 30 | all GM turns | 3.487 s | 3.552 s | +86.4 ms | 1/6 |

The release baseline already includes the seller-desk fix. Its season-30 final-pick median was 457 ms in this workload. The first six season-30 GM turns each had a median between 338 and 411 ms. At season one, the seven turns before the last pick took 25 to 51 ms each. The remaining age-related slowdown spans multiple turns. The recorded draft loops also include different numbers of GM turns at the two ages, so cross-age totals combine pick time and opportunity count.

The [paired measurements](draft-pick-price-results.json) preserve the original timing samples, the per-pick medians and the checkpoint, settled-career and price digests.
