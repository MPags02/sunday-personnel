# Matched sixth-season throws and pocket contact (#323)

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47641800432) reproduced all 48 season controls and 13,056 games on the released [`dbee1d22`](https://github.com/MPags02/sunday-personnel/commit/dbee1d2246737319ac42d68c9c8f8f6f69923485). Each of the eight sixth-season careers also reproduced its first fixture exactly in an unchanged replay. The variants played 2,176 paired games each with the same teams and fixture seeds as the corresponding unmodified sixth-season games. Attempts and sacks reconciled with every variant gamebook. Variant results never feed into the original career.

The release variant delays the first scheduled throw by the measured year-one to year-six difference for each seed (+6 to +86 ms). The pocket-contact variant shortens the time from threat to contact by the measured sack-contact difference (5 to 72 ms). It applies after the rusher comes free and leaves open-field scramble pursuit alone. The combined variant applies both. [Timing observations](https://github.com/MPags02/sunday-personnel/blob/fae5f3c2f7de5149ce62f97042a70aca9f76ccc9/Tools/Experiments/SacksAcrossSeasons/rush-and-release-clock-results.md)

| Sixth-season intervention | Official attempts | Official sacks | Sack rate | Paired change | 95% interval |
| --- | ---: | ---: | ---: | ---: | ---: |
| Unmodified | 145,287 | 9,721 | 6.27% | | |
| Delay the scheduled throw | 145,288 | 9,986 | 6.43% | +0.159 pp | +0.040 to +0.273 pp |
| Shorten pocket contact time | 145,032 | 9,909 | 6.40% | +0.123 pp | +0.069 to +0.179 pp |
| Apply both | 144,923 | 10,160 | 6.55% | +0.279 pp | +0.180 to +0.399 pp |

Rates divide by official attempts plus sacks. The paired estimates give equal weight to each career, and the intervals use 10,000 paired resamples. The unmodified eight-career rate fell by 1.574 points from season one to season six. Together the two interventions recovered about 18% of that decline and increased sacks in all eight careers. The paired interaction was −0.003 points (−0.048 to +0.051).

| Sixth-season intervention | Change in pressures per charted official dropback | Change in sacks per charted pressure |
| --- | ---: | ---: |
| Delay the scheduled throw | +1.090 pp | −0.340 pp |
| Shorten pocket contact time | −0.040 pp | +0.504 pp |
| Apply both | +1.038 pp | +0.152 pp |

The later release mainly increased pressure exposure. The shorter last step mainly increased sack conversion. The two timing changes together left 1.295 percentage points of the original opening-versus-sixth-season decline. The timing bands in the prior report describe associations across naturally played games, while this replay measures the effect of changing two particular clocks. The remaining work can isolate quarterback pressure recognition and escape decisions with the same fixtures. [Issue #323](https://github.com/MPags02/sunday-personnel/issues/323)
