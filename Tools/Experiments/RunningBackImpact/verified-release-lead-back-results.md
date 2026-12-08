# Lead-back moves in the released engine and NFL

The eight six-season careers reproduce all 48 checked released ledgers. The new ledger reconciles
all player and situation counts to the same running-back handoff yardage in each season.

| Minimum carries | Source | Lead-back moves | Raw slope | Adjusted slope | Same lead | Adjusted change SD with same lead |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 80 | Engine | 193 | +0.464 [+0.375, +0.547] | +0.473 [+0.392, +0.547] | 482 | +0.575 |
| 80 | NFL 2016–25 | 33 | +0.238 [+0.012, +0.457] | +0.259 [+0.036, +0.461] | 129 | +0.565 |
| 100 | Engine | 170 | +0.465 [+0.370, +0.545] | +0.476 [+0.395, +0.542] | 482 | +0.575 |
| 100 | NFL 2016–25 | 31 | +0.237 [+0.017, +0.456] | +0.249 [+0.029, +0.449] | 129 | +0.565 |
| 150 | Engine | 85 | +0.578 [+0.505, +0.705] | +0.584 [+0.514, +0.683] | 426 | +0.541 |
| 150 | NFL 2016–25 | 18 | +0.328 [-0.088, +0.672] | +0.315 [-0.009, +0.610] | 112 | +0.585 |

At 100 carries, the eight engine careers contribute these counts and mean destination shares.

| Seed | Moves | New lead share of destination handoffs |
| ---: | ---: | ---: |
| 381021 | 19 | 56.2% |
| 381047 | 18 | 56.7% |
| 381073 | 19 | 55.3% |
| 381091 | 21 | 56.0% |
| 381107 | 27 | 56.6% |
| 381131 | 21 | 54.5% |
| 381163 | 23 | 53.3% |
| 381191 | 22 | 56.7% |

The slope relates the incoming back’s prior YPC advantage over the outgoing lead to
the destination club’s change in YPC. Adjusted yards subtract the other clubs’ mean
at the same down, distance and field zone, with the season mean for rare situations.
Intervals resample whole simulated careers or NFL destination clubs. Lead-back moves
coincide with changes in blocking, opponents, usage and health, so the slopes are associations.
Engine carries are RB handoffs. The NFL set also includes designed FB and HB carries.
## Who accounts for the transfer association

At 100 carries, the engine slope exceeds the NFL estimate by +0.227 adjusted yards per carry per one-yard prior advantage. Independently resampling the eight careers and 19 NFL destinations gives a 95% interval of [+0.017, +0.469].
The new lead averaged 55.6% of destination back carries in the engine and 55.1% in the NFL comparison.

| Engine component | Slope and 95% career-resampled interval |
| --- | ---: |
| Lead backs | +0.422 [+0.380, +0.467] |
| Other backs | +0.038 [-0.049, +0.112] |
| Carry share | +0.017 [-0.006, +0.035] |
| Total | +0.476 [+0.395, +0.542] |

The end-point average shares weight the two groups' efficiency changes. The remaining term is the change in lead share times the groups' average efficiency difference. These three terms add to every observed team change before fitting the slopes. Other backs are the non-lead rushing group in each destination season. The comparison source has lead share and team change but lacks the player totals needed for the same NFL split.

## Verification

The [recovered hosted run](https://github.com/MPags02/sunday-personnel/actions/runs/48037492456) tested the released engine at `26b041c2`. All 48 season ledgers matched the independently downloaded original release summaries byte for byte. The new ledgers reconcile every player and situation to the same carry counts and yards, and the report above reproduces the hosted output exactly.

- first-four artifact 16159445882 has SHA-256 `a183ff3b44b2d26f1c92852d47d77ee29dae6e1e481012ae27461dfbcf85ddda`.
- second-four artifact 16157914437 has SHA-256 `05c24d8485b32ecefbe64bf89229400d6248a0403fa37216f090750dd410cdfa`.

The hosted comparison artifact 16159151483 has SHA-256 `7d7cc0e7f8ee6828011f39dd8cb26d650d9b1c361ee8a00955199181038af27b`.

Unpack both tar files into one directory to reproduce the analysis.

```sh
python3 -B Tools/Experiments/RunningBackImpact/compare-moves.py report /path/to/ledgers
python3 -B Tools/Experiments/RunningBackImpact/lead-back-components.py /path/to/ledgers
```
