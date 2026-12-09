# Verified camp trade-price comparison on Apple Silicon

The trial compared the published engine at `cc15086c603c88d298134cbd072ed758abab039e` with the camp-only cache at `80ffbd70ef978054250106e7901a12e4830435bd`. Both arms reopened the same generated checkpoints. All ten paired drafts and all ten paired Week 9 seller desk runs matched their complete settled careers byte for byte. The focused core job passed 35 cases, including both published pressure suites. [Apple job 148001209672](https://github.com/MPags02/sunday-personnel/actions/runs/48213510168/job/148001209672) · [Core job 147995450102](https://github.com/MPags02/sunday-personnel/actions/runs/48213510168/job/147995450102)

The original goal was to speed up the final GM draft action, when the trade desks run. At season 30, the paired median final action was 15.824 ms slower and only three of six pairs improved. The six ordinary-plus-final drafts were 324.868 ms slower at the paired median. Season-one final actions improved by 36.535 ms in the paired median, with three of four pairs faster. Week 9 still takes the original pricing path. Keep the trial outside the release queue because the measured season-30 final action did not improve.

The compact data reproduces the hosted summary byte for byte. A second calculation checked all ten ordered drafts, both checkpoint and settled digests per age and workload, and the paired changes for all six table rows. [Artifact 16269806594](https://github.com/MPags02/sunday-personnel/actions/runs/48213510168/artifacts/16269806594)

Archive SHA-256 `1e56dfdb4a3c33bbbd655caa8cb2769749d26b5d135c201e0ad9233cd41040bb`.

## Original phase measurements

Each pair starts from the same draft or Week 9 checkpoint. Both paths require identical settled careers.

| Completed seasons | Action | Pairs | Baseline median | Review median | Paired median review change | Review faster |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Final GM action | 4 | 204.611 ms | 172.901 ms | -36.535 ms | 3 |
| 1 | All GM actions | 4 | 509.920 ms | 485.395 ms | -43.528 ms | 3 |
| 1 | Week 9 seller desk (13 players moved) | 4 | 95.340 ms | 97.727 ms | -1.686 ms | 3 |
| 30 | Final GM action | 6 | 569.361 ms | 565.292 ms | +15.824 ms | 3 |
| 30 | All GM actions | 6 | 4565.224 ms | 5053.438 ms | +324.868 ms | 2 |
| 30 | Week 9 seller desk (15 players moved) | 6 | 184.539 ms | 182.894 ms | -3.633 ms | 4 |

All checkpoints come from the same generated career. Draft times cover the complete action.
