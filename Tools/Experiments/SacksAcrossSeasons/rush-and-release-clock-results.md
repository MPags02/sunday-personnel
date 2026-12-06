# The first free rusher and the quarterback's release across career seasons

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47640251425) ran eight careers and 13,056 regular-season games on released [`dbee1d22`](https://github.com/MPags02/sunday-personnel/commit/dbee1d2246737319ac42d68c9c8f8f6f69923485). Each of the 48 seasons matched the earlier observer's exact game, attempt, sack, pressure, release-time and scramble totals. Timing bands independently reconcile their attempts, sacks and scrambles. The first scheduled release comes from the called first read. The planned release can include the second read. Both times are captured before the engine resolves the play.

| Metric | Season 1 | Season 6 |
| --- | ---: | ---: |
| Official sacks per attempt plus sack | 7.84% | 6.27% |
| Mean time until the first rusher came free | 2.7245 s | 2.7250 s |
| Mean first scheduled release | 2.061 s | 2.019 s |
| Mean planned release | 2.140 s | 2.096 s |
| Share of attempts, sacks and scrambles with a rusher free by the planned release | 32.44% | 29.52% |
| Sacks per play among those early rushes, including scrambles | 23.05% | 20.39% |
| Mean time from the first free rusher to contact on a pressured sack | 0.678 s | 0.712 s |

The release and rush means use the 159,489 and 160,857 plays with both recorded clocks. The early-rush share uses all recorded attempts, sacks and scrambles, including the 555 and 631 plays without a complete clock.

| Timing grouping | Exposure change | 95% paired interval | Change inside timing bands | 95% paired interval |
| --- | ---: | ---: | ---: | ---: |
| Absolute first-free time | −0.111 | −0.325 to +0.087 | −1.463 | −2.062 to −0.932 |
| First-free time relative to the first scheduled release | −0.627 | −1.038 to −0.274 | −0.947 | −1.475 to −0.562 |
| First-free time relative to the planned release | −0.708 | −1.201 to −0.304 | −0.866 | −1.315 to −0.539 |

Effects are percentage points of the official sack rate, using attempts plus sacks. Each grouping distributes the same −1.574 point paired change using the average of the two seasons' weights and rates. The intervals resample the eight paired careers 10,000 times. Using dropbacks including scrambles gives the same pattern: exposure by the planned release contributes −0.692 points and the changes inside those bands contribute −0.775 points.

The typical rusher comes free at almost the same time. The scheduled release comes about 42–44 milliseconds earlier, and the share with a free rusher before the planned release falls by 2.92 points. All three early timing bands also have fewer sacks per official dropback. For a rusher more than 0.6 seconds early, that rate fell from 6,757 of 16,707 (40.44%) to 5,457 of 15,110 (36.12%). Contact on sacks took about 34 milliseconds longer after the first rusher came free. These are aggregate associations from the same released engine. The next comparison can test passer release and pursuit-to-contact separately under matched rosters. [Prior situation and pressure study](https://github.com/MPags02/sunday-personnel/blob/672a305463350a12328f294c3ffcbc444f90f233/Tools/Experiments/SacksAcrossSeasons/released-passing-situations-results.md)
