# Rival trade pick forecasts during the GM draft

Each pair opens the same draft checkpoint. The hosted workflow requires identical final saved careers.

| Completed seasons | Action | Pairs | Baseline median | Review median | Paired median review change | Review faster |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Final GM action | 4 | 191.347 ms | 181.627 ms | -7.161 ms | 2 |
| 1 | All GM actions | 4 | 498.260 ms | 477.981 ms | -13.006 ms | 3 |
| 30 | Final GM action | 6 | 395.523 ms | 391.172 ms | +0.528 ms | 3 |
| 30 | All GM actions | 6 | 3154.057 ms | 3418.829 ms | +403.059 ms | 2 |

Both checkpoints come from the same generated career. Timing includes all work inside the GM action.

The [hosted Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/48023863909/job/147338960615) checked full settled careers byte for byte and checked every ordered pick at ages one and 30. The report above was reproduced from all 20 compact timing samples. Its archive SHA-256 is `77556d5baea727dce3bb8f59aa3b36ac7e54c4a9a11ca59c770e562ff6c1c028`. The portable jobs passed 36 cases each, including the original pressure references.

On this career the age-one final action changed by a paired median of −7.161 ms and won two of four pairs. At age 30 it changed by +0.528 ms and won three of six pairs. Across all age-30 turns it changed by +403.059 ms at the paired median, with two of six faster. The final-action gains are inconsistent and this candidate remains outside the Mac release queue. The separately staged seller-desk buyer-eligibility review has its own control and timing.
