# Attached tight-end first reads when the coach batch is held

The queued change reduced the elite attached tight end’s first-target advantage by **0.82 percentage points on GM teams**, across the original and held-out cohorts. The pooled rival estimate was **−0.22 percentage points**, with an interval spanning zero. The pooled intervals for sack rates, scoring margins, and wins span zero for both audiences. These results apply when the coach-ratings batch is held and the intervening restored queue rows apply. [Exact control](https://github.com/MPags02/sunday-personnel/commit/fc7acec6ac311ea9836b8eefa7f6744c6ecde1a1) · [Exact trial](https://github.com/MPags02/sunday-personnel/commit/2ac734284d0b56ee9702c68fe62b3e21059b7c97) · [Hosted comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48094549955)

| Calendars | Teams | First-target share change, percentage points | Sack-rate change, per 100 pass calls | Scoring-margin change, points per game |
| --- | --- | ---: | ---: | ---: |
| Original | GM | −0.75 [−1.38, −0.14] | +0.54 [+0.01, +1.05] | −0.71 [−1.63, +0.25] |
| Held-out | GM | −0.89 [−1.52, −0.34] | −0.37 [−0.73, −0.05] | −0.07 [−0.75, +0.68] |
| Pooled | GM | −0.82 [−1.25, −0.40] | +0.08 [−0.25, +0.44] | −0.39 [−0.96, +0.20] |
| Original | Rival | −0.20 [−0.70, +0.32] | −0.04 [−0.36, +0.27] | −0.18 [−0.91, +0.53] |
| Held-out | Rival | −0.24 [−0.75, +0.21] | +0.11 [−0.15, +0.38] | −0.06 [−1.17, +1.08] |
| Pooled | Rival | −0.22 [−0.57, +0.13] | +0.03 [−0.18, +0.24] | −0.12 [−0.82, +0.56] |

Each estimate compares the 92-versus-75 skill advantage before and after the change. The intervals resample paired calendars. First-target share divides by targeted passes and sack rate divides by all pass calls. Both engine builds matched all 2,176 game and starter entries. The control passed 56 core cases and the trial passed 57, including both unchanged pressure reference suites. [Control gate](https://github.com/MPags02/sunday-personnel/actions/runs/48094549955/job/147577002142) · [Trial gate](https://github.com/MPags02/sunday-personnel/actions/runs/48094549955/job/147577001449)

In the [separate coach-landed projection](https://github.com/MPags02/sunday-personnel/blob/88d564d29bacc54b12cc4b9e8dca855bbc4f6e3a/Tools/Experiments/TightEndFirstRead/parked-slot-attached-separation-results.md), first-target share fell 0.73 points for GM and 0.65 for rivals. The restored queue uses the existing tight-end patch and the shared Mac gate on its actual published predecessor. The wider running-back and linebacker effects remain open under #327.

## Reproduction

The pinned reducer reproduced the hosted comparison byte for byte. The pooled results use the same paired-calendar bootstrap across all 32 seeds.

| Artifact | SHA-256 |
| --- | --- |
| [Before](https://github.com/MPags02/sunday-personnel/actions/runs/48094549955/artifacts/16184546700) | `f6010286c3ac088a7c19dbc6334233b9d176c921d8b8713be02c490767180e19` |
| [After](https://github.com/MPags02/sunday-personnel/actions/runs/48094549955/artifacts/16182954256) | `cbbb581eaa920218cbf691c77e22dc11613a032ebd179b9d6f18998984477596` |
| [Comparison](https://github.com/MPags02/sunday-personnel/actions/runs/48094549955/artifacts/16183019219) | `93b9ccf04665491f9db5d6df53768f8c76ad3ee1907ff166027cd713b78539fe` |
