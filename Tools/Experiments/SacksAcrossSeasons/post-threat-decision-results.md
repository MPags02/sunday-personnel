# Quarterback responses to a free rusher across career seasons (#323)

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47643811011) matched all 48 completed seasons and 13,056 games on released [`dbee1d22`](https://github.com/MPags02/sunday-personnel/commit/dbee1d2246737319ac42d68c9c8f8f6f69923485). Each of the eight sixth seasons also reproduced its unchanged first fixture and its recognition counters. Each intervention then played 2,176 games with the same sixth-season clubs, weekly plans and seeds. Every game reconciled attempts and sacks with its box score.

The sample measures a quarterback's awareness and speed on the branch where a rusher came free before the planned throw and stopped the scheduled progression. The recognition arm restores the season-one mean awareness for that decision, a shift of −3.59 to −12.80 rating points by seed. The escape arm restores the season-one mean speed for crossing the rush, a shift of −2.79 to +6.00 points. The two arms leave the scheduled release and protection-call inputs in place. They use current game state after every play in each replay.

| Intervention on the sixth-season fixtures | Change in official sack rate | 95% paired interval | Change in recognition on the decision branch | Change in sacks per charted pressure |
| --- | ---: | ---: | ---: | ---: |
| Restore season-one recognition inputs | +0.666 pp | +0.466 to +0.899 pp | −4.612 pp | +2.525 pp |
| Restore season-one escape inputs | −0.106 pp | −0.182 to −0.035 pp | +0.057 pp | −0.202 pp |
| Restore both | +0.556 pp | +0.296 to +0.838 pp | −4.553 pp | +2.325 pp |

Official sack rate uses attempts plus sacks. Each career receives equal weight. Intervals resample those eight paired careers 10,000 times. Changing recognition increased sacks in all eight careers while shifting charted pressure exposure by only −0.045 points. Discards on the decision branch fell by 3.864 points and sacks on that branch rose by 3.035 points. The escape inputs alone moved the league sack rate in the opposite direction. With both sets restored, the replay recovered about 35% of the original 1.574-point drop.

The recognition rule compares quarterback awareness with a fixed 65. Over the observed careers, more experienced passers see the rush and get rid of the ball more often under that same absolute comparison. This effect is separate from the awareness used to make the line's protection call. Test whether using the existing coverage disguise read in the post-threat recognition decision preserves the opening pressure profile and reduces the later drop. The earlier clock interventions measured a different path in the same games. [Previous replay](https://github.com/MPags02/sunday-personnel/blob/9db80ee98467e89d1aa0b1aec612284f77ca4a98/Tools/Experiments/SacksAcrossSeasons/matched-timing-intervention-results.md) · [Issue #323](https://github.com/MPags02/sunday-personnel/issues/323)
