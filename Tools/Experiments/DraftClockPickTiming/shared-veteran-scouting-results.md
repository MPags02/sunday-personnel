# Share veteran scouting film during a draft turn

The film-only review saved a paired median of **0.584 seconds across 11 GM draft actions at season 30**. All six pairs improved. The eight separate veteran scans saved **0.259 seconds**, also in all six pairs. At season one the draft actions moved by **+0.028 seconds** across four pairs, with two faster and two slower. [Apple Silicon comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47966549357/job/147148233806)

The run used the same saved draft checkpoint for both builds at each age and alternated the order. Every resulting career and set of veteran alternatives matched byte for byte. The isolated veteran scans and GM action times come from separate parts of the measurement. The result covers one generated career at two ages. [Released comparison base](https://github.com/MPags02/sunday-personnel/commit/d4230fb2155427db5c4adf8c0647b856b1ce387a) · [Film-only review](https://github.com/MPags02/sunday-personnel/commit/33c2af011b2e91652e43e79c1c6a8ffa3b9d6bc0)

| Season | Timed workload | Steps | Baseline median | Film review median | Paired median change | Faster pairs |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | All GM draft actions | 8 | 0.391 s | 0.417 s | +0.028 s | 2/4 |
| 1 | Eight veteran scans | 8 | 0.016 s | 0.016 s | +0.000 s | 2/4 |
| 30 | All GM draft actions | 11 | 3.134 s | 2.605 s | -0.584 s | 6/6 |
| 30 | Eight veteran scans | 8 | 1.237 s | 0.978 s | -0.259 s | 6/6 |

The [compact timing record](shared-veteran-scouting-results.json) retains the paired totals and checkpoint, career and alternative digests. Its timing summary was regenerated from the individual trials. The artifact matched SHA-256 `0fd9a26bf028c68743c98bd33480326d8727d8c1c959c9c234dbde8880afabe9`.

The spring-and-agent review includes the same film cache. Its timings use its own full-draft run, and it serves as the combined release path when spring roster reuse lands. [Combined review](https://github.com/MPags02/sunday-personnel/commit/10d5924575f9d6212f565e455e5fe36872a20bba)
