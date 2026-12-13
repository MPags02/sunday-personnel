# Defensive pass interference placement on published Settings

The published referee selected a random gain after calling interference. The review uses the
charted target depth and keeps the existing whole-yard goal-line limit. It excludes a throw
tipped by a rusher and targets at most one yard past scrimmage from this catch-point flag.
The review keeps the released probability for its remaining eligible throws and the existing
defensive holding, illegal contact and roughing decisions.

The league's rules require the act to occur beyond one yard and before the ball is
touched. They enforce it at the foul, with a separate end-zone rule.
[2026 NFL rulebook, Rule 8, Section 5](https://static.www.nfl.com/image/upload/fl_attachment/league/tqivdkzt9mu6wdgsh1ku.pdf#page=40)

## Matched replay

| In 544 games per build | Published | Review |
| --- | ---: | ---: |
| Interference flags and resulting automatic first downs | 383 | 304 |
| Flags following a line tip | 34 | 0 |
| Other flags on targets at most one yard past scrimmage | 26 | 0 |
| Interference flags per club-game | 0.3520 | 0.2794 |
| Penalty yards per interference flag | 11.572 | 16.428 |
| Median penalty yards | 9 | 14 |
| Flags gaining at least 20 yards | 75 | 98 |
| Other accepted live defensive fouls | 525 | 521 |
| Points per club-game | 20.012 | 20.135 |
| Pass attempts | 34,861 | 34,660 |
| Sacks | 3,365 | 3,337 |
| Interceptions | 799 | 797 |
| Officially booked line tips | 870 | 934 |

The released trace tied all 383 accepted flags to their original passes across 86,329 snaps.
Of the 323 published flags remaining after the tip and depth checks, 297 had different
yardage from the charted placement. One game's original 33-yard deep target was enforced
at 19 yards. A target in the end zone from the 9-yard line received four yards.
The review's 304 accepted flags all passed both checks, awarded their charted yards
within the existing one-yard limit, and recorded one automatic first down per flag.
Both arms repeated 272 complete gamebooks with observation disabled.

The revised placement can change the next series, so the paired outcome differences include
subsequent game situations. The original and revised scores matched in 389 games. The
review does not replace the existing referee trigger with a contact model and does not
address the remaining overall frequency gap in issue #337.

## Evidence

- [Published Settings](https://github.com/MPags02/sunday-personnel/commit/61fd5545e9c1e4979c49fef31066e425d17c666f)
- [Reproduction job](https://github.com/MPags02/sunday-personnel/actions/runs/49099743046/job/151034894823)
- [Exact product review](https://github.com/MPags02/sunday-personnel/commit/36be83e238d8660842358aae6761b2e08e4bfc08)
- [Paired replay jobs](https://github.com/MPags02/sunday-personnel/actions/runs/49100569606)

| Archived input | Artifact ID | ZIP SHA-256 |
| --- | ---: | --- |
| Published reproduction | 16670118828 | `1b3b99856ec3ee32d1a5d50a8170ad24e189919c484a4615b9570a2971b7ec9f` |
| Paired published release | 16670164811 | `6c99385ec879ab29a1710bfea907e539b64201a240ad1b1a80a6f8ce7626248c` |
| Paired review | 16670956168 | `80d822315641fbd6feaa61445d9f541622b38c46fd89cfb084fc4c95f0fb7596` |
