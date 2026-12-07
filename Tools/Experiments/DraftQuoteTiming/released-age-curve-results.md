# Career-age timing for spring roster reuse

Apple arm64 measured the released spring-bidding implementation and the queued roster-reuse review in the same job. The released engine generated one deterministic career with seed 64511. At seasons 1, 10, 20 and 30, both builds opened the same week 5, week 8 and offseason saves. Each checkpoint ran four matched pairs with alternating run order. The workflow required the complete post-run career digest to match in all eight runs at each checkpoint. All 48 pairs matched.

[Released engine](https://github.com/MPags02/sunday-personnel/commit/2193553ca2bfde2752e30fa3e6667f1670bb99cb) · [Roster-reuse review](https://github.com/MPags02/sunday-personnel/commit/1b0f466da7cd5aff6e5ee9d741e34caffa49c6ec) · [Apple job](https://github.com/MPags02/sunday-personnel/actions/runs/47843156973/job/146774783268)

## Measured changes

The cells show the median paired change in seconds, followed by the number of pairs that ran faster. Negative values are faster. The offseason workload sums the timed actions from retention through Opening Day.

| Season | Scheduled week | Injury-review week | Six spring bidding rounds | Average GM draft action | Final GM draft action | Full offseason |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | +0.005 (1/4) | -0.083 (3/4) | -0.243 (4/4) | -0.006 (3/4) | -0.004 (3/4) | -0.417 (4/4) |
| 10 | +0.048 (1/4) | -0.037 (3/4) | -0.502 (4/4) | +0.000 (2/4) | -0.042 (3/4) | -0.717 (4/4) |
| 20 | +0.012 (2/4) | +0.079 (1/4) | -0.575 (4/4) | +0.004 (2/4) | 0.000 (2/4) | -0.483 (4/4) |
| 30 | +0.005 (2/4) | -0.031 (3/4) | -0.516 (4/4) | +0.000 (2/4) | +0.013 (2/4) | -0.552 (4/4) |

Every pair improved for spring bidding and the full offseason at every tested age. At season 30 the arm medians were 5.578 s and 5.081 s for spring bidding, and 14.222 s and 13.702 s for the full offseason. The paired savings were 0.516 s and 0.552 s. The season-30 mean GM draft action was 0.242 s in both arms, and the final action's paired median increased by 0.013 s. The biggest measured increases outside the offseason were 0.048 s for the season-10 scheduled week and 0.079 s for the season-20 injury-review week.

The four seasons use one career and one hosted machine. That scope supports the existing spring roster-reuse release review. The broader GM draft and weekly slowdown remain open under #445.

The [timing summary](released-age-curve-results.json) contains the two arm medians, paired median and faster pair count for every measured action, plus all checkpoint sizes and settled-career digests. The hosted artifact summary was independently regenerated from the 96 trial timing records and 12 checkpoint records.
