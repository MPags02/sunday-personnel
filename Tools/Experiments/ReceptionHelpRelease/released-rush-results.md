# Reception tackle help across the released rush update

The eight original #440 opening-roster fixture sets match across the published engines `7b2b0ee4` and `88a531fe`. Each arm replays 2,176 games and reconciles on-field tackle credits to the official player lines. Help is the share of tackles on non-scoring, non-fumble completions with a second credited defender. The NFL column reuses the original 1,359-game nflverse sample from 2021–25.

| Air yards | Before #572 | After #572 | NFL 2021–25 |
| --- | ---: | ---: | ---: |
| behind line | 4,488 / 16,931 (26.51%) | 4,032 / 15,597 (25.85%) | 3,002 / 12,014 (24.99%) |
| 0–4 | 6,383 / 33,204 (19.22%) | 5,886 / 27,608 (21.32%) | 3,218 / 16,191 (19.88%) |
| 5–9 | 2,483 / 26,214 (9.47%) | 2,010 / 20,824 (9.65%) | 2,327 / 12,784 (18.20%) |
| 10–14 | 316 / 5,217 (6.06%) | 561 / 9,260 (6.06%) | 681 / 5,294 (12.86%) |
| 15–19 | 71 / 1,308 (5.43%) | 256 / 4,427 (5.78%) | 363 / 3,322 (10.93%) |
| 20–24 | 59 / 999 (5.91%) | 78 / 1,517 (5.14%) | 98 / 1,325 (7.40%) |
| 25–29 | 34 / 795 (4.28%) | 46 / 1,190 (3.87%) | 33 / 573 (5.76%) |
| 30–39 | 47 / 458 (10.26%) | 71 / 822 (8.64%) | 25 / 480 (5.21%) |
| 40+ | 17 / 164 (10.37%) | 12 / 271 (4.43%) | 13 / 253 (5.14%) |
| 0–9 | 8,866 / 59,418 (14.92%) | 7,896 / 48,432 (16.30%) | 5,545 / 28,975 (19.14%) |
| 10–19 | 387 / 6,525 (5.93%) | 817 / 13,687 (5.97%) | 1,044 / 8,616 (12.12%) |
| 20–29 | 93 / 1,794 (5.18%) | 124 / 2,707 (4.58%) | 131 / 1,898 (6.90%) |
| 30+ | 64 / 622 (10.29%) | 83 / 1,093 (7.59%) | 38 / 733 (5.18%) |

| Deeper band less shallower band | Before, pp | After, pp | Paired change, pp | NFL, pp |
| --- | ---: | ---: | ---: | ---: |
| 15–19 less 10–14 | -0.63 [-1.68, +0.43] | -0.28 [-1.30, +0.92] | +0.35 [-1.20, +2.27] | -1.94 |
| 20–24 less 15–19 | +0.48 [-0.70, +1.69] | -0.64 [-2.47, +0.83] | -1.12 [-3.60, +1.00] | -3.53 |
| 25–29 less 20–24 | -1.63 [-3.42, -0.01] | -1.28 [-2.52, +0.34] | +0.35 [-2.12, +3.32] | -1.64 |
| 20–29 less 10–19 | -0.75 [-1.95, +0.55] | -1.39 [-2.28, -0.62] | -0.64 [-1.72, +0.38] | -5.21 |
| 30+ less 20–29 | +5.11 [+3.22, +7.62] | +3.01 [+1.59, +4.30] | -2.09 [-4.87, +0.29] | -1.72 |

Intervals resample the eight matched fixture sets together. Estimates for individual coverage groups are descriptive.

| Coverage and air yards | Before #572 | After #572 | After safety helpers |
| --- | ---: | ---: | ---: |
| 20–24 · Disguised zone | 18 / 410 (4.39%) | 32 / 669 (4.78%) | 21 |
| 20–24 · Pressure man | 31 / 410 (7.56%) | 33 / 587 (5.62%) | 25 |
| 20–24 · Split safeties | 10 / 179 (5.59%) | 13 / 261 (4.98%) | 10 |
| 25–29 · Disguised zone | 9 / 353 (2.55%) | 17 / 486 (3.50%) | 11 |
| 25–29 · Pressure man | 16 / 322 (4.97%) | 21 / 473 (4.44%) | 20 |
| 25–29 · Split safeties | 9 / 120 (7.50%) | 8 / 231 (3.46%) | 6 |

## What persists on the published engine

The 25–29-yard band is lower than 20–24 in both point estimates. Its after-release contrast
is −1.28 percentage points, with a paired fixture interval of −2.52 to +0.34. That particular
reversal has no positive evidence in the current sample. The 20–24 versus 15–19 estimate
also slopes down after the rush update, with an interval that includes no difference.

The broader increase at 30 or more air yards persists. It's 7.59% at 30+ versus 4.58% at
20–29, a difference of +3.01 percentage points [1.59, 4.30]. The same NFL denominator
falls by 1.72 points between those bands. The after-release 30–39 row accounts for 71 of
the 83 assisted tackles beyond 30, and intermediate help remains low at 5.97% for 10–19
versus 12.12% in the pinned NFL sample. The interval on the change in the 30+ reversal
includes zero, so the smaller point estimate does not establish a release effect.

These are gamebook outcomes from both published engines. The older experiment instrumented
hold duration and projected safety distance. The remaining gap can be checked against that
geometry after Claude's [shell-landmark issue #427](https://github.com/MPags02/sunday-personnel/issues/427)
lands. [Issue #440](https://github.com/MPags02/sunday-personnel/issues/440) stays open for
that comparison. The report reducer reproduced the [hosted result](https://github.com/MPags02/sunday-personnel/actions/runs/48244602177)
byte for byte after verifying all three archive checksums.
