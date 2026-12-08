# Play-clock timeouts across full current-engine seasons

The replay used published `cc15086c`. The treatment disabled the branch that spends an offensive timeout on an ordinary snap. Regular clock management and the rest of the engine used the same source. Two groups of 24 frozen opening calendars each contributed 6,528 regular-season fixtures per arm.

| Cohort | Released points per club-game | With the branch disabled | Paired change [95% interval] | Week 1 change [95% interval] |
| --- | ---: | ---: | ---: | ---: |
| Matched | 18.644 | 19.127 | +0.483 [+0.250, +0.723] | +0.613 [−0.086, +1.316] |
| Held-out | 19.035 | 19.289 | +0.254 [+0.018, +0.499] | +1.249 [+0.674, +1.859] |

Intervals resample complete calendar pairs. On average across the 48 calendars, disabling the rule added 0.368 points per club-game. Mean scoring increased in both groups. The held-out effect was larger in Week 1 than across the full season.

| Cohort | All club-seasons below 200 | All club-seasons below 236 | Lowest opening-offense quartile below 200 | Lowest opening-offense quartile below 236 |
| --- | ---: | ---: | ---: | ---: |
| Matched | 96 → 83 | 174 → 162 | 65 → 56 | 100 → 93 |
| Held-out | 90 → 84 | 160 → 147 | 60 → 61 | 97 → 93 |
| Both | 186 → 167 | 334 → 309 | 125 → 117 | 197 → 186 |

The season tenth percentile increased from 187 to 194 in the matched group and from 189 to 197 in the held-out group. In the held-out group, one more team from the lowest opening-offense quartile finished below 200. Quartile membership comes from the frozen opening rosters and is held fixed across arms.

The result establishes a current-engine scoring effect from the timeout branch. The replay removed that source of head-coach influence for every team, so a shipping rule still needs evidence on timeout usage and the scoring tail. The full disable remains an experiment for [#123](https://github.com/MPags02/sunday-personnel/issues/123). Claude’s [#571](https://github.com/MPags02/sunday-personnel/issues/571) owns the separate completion-efficiency work.

## Verification

Four unchanged repeats matched their frozen current-engine calendars exactly. Two variant calendars also repeated exactly in the hosted jobs. The pinned reducer reproduced the uploaded report byte for byte. A separate calculation reconciled each club's score to the game ledger, checked all 13,056 fixture pairs, independently regenerated the paired intervals, and reproduced the two low-score thresholds and the lowest-quartile counts. The fixture score changed in 6,499 of 6,528 matched fixtures and 6,500 of 6,528 held-out fixtures.

[Baseline replay](https://github.com/MPags02/sunday-personnel/actions/runs/48145968106) · [Timeout replay and report](https://github.com/MPags02/sunday-personnel/actions/runs/48156606769) · [Reducer on the checked observer](https://github.com/MPags02/sunday-personnel/blob/8dcf8698ff6cb8a432fadd02f4f56669f4f63aa5/Tools/Experiments/ScoringAcrossTheLeague/trade-batch-scoring.py)

| Cohort part | Baseline artifact ID | Baseline ZIP SHA-256 | Variant artifact ID | Variant ZIP SHA-256 |
| --- | ---: | --- | ---: | --- |
| Matched first | 16210650365 | `1718420a061f57cc73451be688393e874175f7c682573d41e6662601006ff90d` | 16214336934 | `3ad797331f2436e7d5c5d68d7b3b364fd2561aa8aa810aadf47d4dcffec632a9` |
| Matched second | 16210256479 | `eea48c536c1e07a083ae0a24db253cec082ba14870d4658a7575c61507e83437` | 16215022335 | `82da36261d4a6933d129aa07315fb30fb1a042031d63fdaf927308134349b92e` |
| Held-out first | 16208783960 | `0fa358fbc3e45e9d421c261e746dc69f7482cadee5cfda0cb5bad257fe396151` | 16214271965 | `dc4a9bbc03be95c9c601566901f95f1d8013302ce9692e1de81562280459546a` |
| Held-out second | 16209765929 | `f109093940345531e140ec49dd1d6c1c130705df7f1dcd5e0a35d735527ff202` | 16214151939 | `a9afa1c0a59563b82d2fcac6324016d89281d744f2ad1ac8c77382ab69d6e411` |

The hosted summary is artifact 16214548438. Its ZIP SHA-256 is `de8e854b88da9dba2df5e28ff23dbfa0c32779d6f6fcc83ed7d9866cb6217e0a`.
