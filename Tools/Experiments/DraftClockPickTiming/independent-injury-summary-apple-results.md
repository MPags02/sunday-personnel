# Archived veteran injury summaries on an independent career

The [first Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/48017986066/job/147315630260) used seed 64511. The [independent run](https://github.com/MPags02/sunday-personnel/actions/runs/48027776664/job/147361845997) used seed 445031. Each compared the same [after-spring control](https://github.com/MPags02/sunday-personnel/commit/2e15bf89098c330db648fb87b5c920d7f034d98c) and [injury-summary review](https://github.com/MPags02/sunday-personnel/commit/ebe96f58ff22c5698db6c763f107431ba9d48a63). The workflows required identical complete careers and veteran alternatives in all ten pairs per seed.

| Career | Age | Action | Baseline median | Review median | Paired median change | Faster |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| initial | 1 | All GM draft actions | 0.605 s | 0.675 s | +0.057 s | 2/4 |
| initial | 1 | Eight veteran scans | 0.034 s | 0.034 s | +0.001 s | 2/4 |
| initial | 30 | All GM draft actions | 3.304 s | 3.084 s | -0.141 s | 4/6 |
| initial | 30 | Eight veteran scans | 1.131 s | 0.805 s | -0.266 s | 6/6 |
| independent | 1 | All GM draft actions | 0.983 s | 1.003 s | -0.038 s | 2/4 |
| independent | 1 | Eight veteran scans | 0.034 s | 0.034 s | -0.001 s | 2/4 |
| independent | 30 | All GM draft actions | 3.709 s | 3.480 s | -0.241 s | 4/6 |
| independent | 30 | Eight veteran scans | 1.486 s | 1.305 s | -0.200 s | 4/6 |

Each season-30 draft came from a different generated career. Across the two late checkpoints the paired median savings ranged from 200 to 266 ms for veteran scans and from 141 to 241 ms across all GM draft actions. Early-career total time moved in opposite directions. Repeated trials within a seed reuse its same draft checkpoint.

## Verified artifacts

- Initial artifact 16152730618 has SHA-256 `414980d3bda60aebe49d7a802b5a6896a2b68d4bde99e9e0f37771750b59c580`. The pinned reducer reproduced each summary byte for byte from 20 timing records.
- Independent artifact 16158481926 has SHA-256 `0eed467f2547fc5d3b77430d8afb63c30133a82fb33e59658bfe8b618ca5e599`. The pinned reducer reproduced each summary byte for byte from 20 timing records.

| Independent age | Checkpoint SHA-256 | Settled career SHA-256 | Veteran alternatives SHA-256 |
| ---: | --- | --- | --- |
| 1 | `8ed6bf5633abe98bbd5ba3789763fb508463de28751b6c09e6069abd279ec692` | `304d1efb4aa45aa2cfd58f29a99b055be10683674f5385e0ac960f259c38abb1` | `cb1310461916dcfe0a97697a52c4b2143f9c21c6ee651d0b94bfff98ad6a2d3c` |
| 30 | `fedf1b04be34da39cc5d3432531c19c855e9cf41f8f61009226413eceb987940` | `5e49e3f0f2247cb34298d841a6b030746979a80a772d1608994f28ef7ff1f853` | `a9ceacb5d8c52c47ee9d9c560628492af5035cbfe9ef9a103b357c6da4c07055` |
