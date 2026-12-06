# Native draft-price fallback on the current contract projection (#445)

The [hosted Mac benchmark](https://github.com/MPags02/sunday-personnel/actions/runs/47592609069) compares [370cc708](https://github.com/MPags02/sunday-personnel/commit/370cc7080e27b93672ac9b35ad383397234a26c2) with [6175f42b](https://github.com/MPags02/sunday-personnel/commit/6175f42bcc81947e8f0a0e83a23bd53e6b3106dc). The baseline projects the existing #445 improvements and b196b morale with b142b held. The fallback reuses the prepared draft depth and exact numerical quote. Both versions use the same Apple compiler annotations.

| Draft checkpoint | GM picks per trial | Baseline median | Fallback median |
| --- | ---: | ---: | ---: |
| First season | 8 | 0.913 s | 0.907 s |
| Tenth season | 11 | 13.637 s | 11.846 s |

Each age used one saved draft state from seed 64511 and four alternating trials per version on the same runner. All eight final career files were byte-identical within each age. Timings sum GM-pick resolution. The run encodes the resulting career after timing the picks.

The tenth-season median fell by 1.79 seconds across 11 picks, or 13.1%. Individual late-career trial totals ranged from 10.37 to 13.92 seconds on the baseline and 8.85 to 14.31 on the candidate. First-season medians were close. The measured fallback is for the real b142b-held outcome. Use the release queue's actual salary outcome to select the appropriate review.
