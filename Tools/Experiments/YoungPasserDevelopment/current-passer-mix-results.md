# Quarterback completion spread by pressure and situation

Each release covers 54 complete seasons from the same six career seeds. The analysis keeps passers with 200 or more official attempts. Within each season it applies the other qualifiers' completion rate in each film group to a passer's own attempts, excluding that passer from the reference. The adjusted spread is the standard deviation of actual minus expected completion rates, averaged across seasons.

| Film grouping | Earlier adjusted spread | Current adjusted spread | Earlier attempts using fallback | Current attempts using fallback |
| --- | ---: | ---: | ---: | ---: |
| Pressure | 5.188 pp | 5.232 pp | 0 / 883,181 | 0 / 869,763 |
| Down and first read | 5.009 pp | 5.096 pp | 2 / 883,181 | 26 / 869,763 |
| Pressure, down and first read | 4.834 pp | 4.912 pp | 2 / 883,181 | 26 / 869,763 |

Unadjusted completion spread was 5.486 pp on the earlier release and 5.556 pp on the current one. The change in how much spread the joint adjustment removed was -0.008 pp (95% paired career-bootstrap interval -0.189 to +0.180 pp). When a player had the only attempts in a group, the reference used all attempts by other qualifiers that season.

| Joint variance accounting | Earlier release (pp²) | Current release (pp²) |
| --- | ---: | ---: |
| Expected mix variance | +5.640 | +5.263 |
| Residual variance | +23.781 | +24.660 |
| Twice the covariance | +1.172 | +1.812 |
| Observed variance | 30.593 | 31.735 |

| Adjacent adjusted net yards per attempt | Earlier correlation | Earlier pairs | Current correlation | Current pairs |
| --- | ---: | ---: | ---: | ---: |
| All adjacent qualifiers | 0.606 | 1,156 | 0.498 | 1,152 |
| Stayed with one club | 0.640 | 1,054 | 0.574 | 949 |
| Changed single clubs | 0.210 | 98 | -0.007 | 140 |
| Multiple clubs in either season | 0.876 | 4 | 0.221 | 63 |

The film labels record pressure, down and intended first-read depth. Measuring actual target depth, player ability and support from the offense would require separate evidence. Correlation by club history is descriptive. This comparison reuses the six verified inputs in [the released passer report](current-release-passer-results.md).
