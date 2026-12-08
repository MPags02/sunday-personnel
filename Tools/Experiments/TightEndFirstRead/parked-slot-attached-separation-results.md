# Attached tight-end first reads at the parked release position

The comparison uses [control](https://github.com/MPags02/sunday-personnel/commit/3fa6378c5b6d73afb944e239b0b186b1f4200824) and [trial](https://github.com/MPags02/sunday-personnel/commit/aa3e06addb248f8a4aae2aca7274f43ff724f517) from [the hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/48026131537). Both arms match 2,176 game and starter entries. The control passed 56 cases and the trial passed 57, including both original pressure references.

| Teams | First-target share lift change (percentage points) | Sacks lift change (per 100 pass calls) | Scoring margin lift change (points per game) |
| --- | ---: | ---: | ---: |
| Original GM | -0.61 (-1.31 to -0.03) | +0.29 (+0.12 to +0.50) | -0.71 (-1.51 to +0.10) |
| Original rival | -0.21 (-0.75 to +0.38) | -0.05 (-0.42 to +0.33) | +0.39 (-0.34 to +1.05) |
| Held-out GM | -0.85 (-1.39 to -0.27) | +0.37 (+0.00 to +0.78) | -0.62 (-1.32 to +0.01) |
| Held-out rival | -1.09 (-1.66 to -0.52) | +0.20 (-0.00 to +0.40) | -0.26 (-1.01 to +0.60) |
| All GM | -0.73 (-1.16 to -0.31) | +0.33 (+0.12 to +0.56) | -0.66 (-1.20 to -0.15) |
| All rival | -0.65 (-1.07 to -0.21) | +0.08 (-0.14 to +0.30) | +0.07 (-0.48 to +0.61) |

Each effect compares the 92-versus-75 rating advantage before and after the patch. Intervals resample paired calendar seeds. First-target share uses targeted passes as its denominator.

The attached-route change reduced the pooled elite first-target advantage by 0.73 percentage points for GM teams and 0.65 for rivals. The elite GM sack-rate difference increased by 0.33 per 100 pass calls. The elite GM scoring-margin advantage fell by 0.66 points per game (-1.20 to -0.15). The rival scoring-margin interval and both win intervals include zero. The target-share result holds at this projected release position, with the higher GM sack-rate difference recorded alongside it.

The projection applies the passing-down and spring rows and holds the Season schedule's App-only row. Use the actual published predecessor and the shared Mac gate. The broader running-back and linebacker effects remain open.

## Reproduction

All three archived digests matched. The hosted reducer reproduced the two original cohort tables. The same paired reducer computed the pooled table.

- Before artifact 16152189792, 13,071 bytes. SHA-256 `4aa9b9c25576ca9ea6eb86aa5fe48a8394299ba48c89202d8cad09b331dd3418`.
- After artifact 16152474094, 13,036 bytes. SHA-256 `f02110cc15d3d734fda4eb2c3d6fafbe5fcd28dc02213d8113dc0bf654a8c92c`.
- Comparison artifact 16152858514, 1,969 bytes. SHA-256 `e8cdbe0e2ca1e3fa7ca33c0c2d7e9bd754076b71c2de6ffccf288101635dee9e`.
