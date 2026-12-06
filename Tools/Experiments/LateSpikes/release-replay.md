# Late spikes on the Mac release candidate (#407)

The [paired replay](https://github.com/MPags02/sunday-personnel/actions/runs/47592229727) played 2,176 regular-season games per engine. All eight fixture and roster digests matched between [public c8299ffa](https://github.com/MPags02/sunday-personnel/commit/c8299ffa51a4213bab127085f0da0ac175cd117c) and [Mac candidate 342afff9](https://github.com/MPags02/sunday-personnel/commit/342afff948a046c6f7d95aab120d65f9707dc6d7). Both engines repeated the first schedule exactly.

| Measure | Public engine | Mac candidate | NFL reference in #407 |
| --- | ---: | ---: | ---: |
| First-half spikes per game | 0.310 | 0.149 | 0.11 |
| Fourth-quarter spikes per game | 0.013 | 0.103 | 0.14 |
| Median fourth-quarter time left | 10.5 seconds | 15 seconds | 15 seconds |
| Median fourth-quarter distance to goal | 21.5 yards | 28.5 yards | 35 yards |

In the public engine, 32 first-half spikes ended the period or possession without another snap. All 324 first-half and all 224 fourth-quarter spikes on the candidate left a next snap at the same spot, with one second and one down used. The 28 public fourth-quarter spikes were all followed by a field-goal attempt. On the candidate, 192 fourth-quarter spikes were followed by a scrimmage play or accepted penalty and 32 by a field-goal attempt.

In the fourth quarter, the candidate spiked 33 times down 1–3, 83 times down 4–8 and 108 times down 9–16. All came with zero timeouts remaining. This sample still has zero tied-game spikes. The source permits a tied-game spike for a club preparing a late kick, and the [separate timeout issue](https://github.com/MPags02/sunday-personnel/issues/404) remains open. The publish decision follows the Mac's normal release checks.
