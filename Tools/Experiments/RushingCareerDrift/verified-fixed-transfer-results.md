# Running-back profiles on identical handoffs

The full first-wrap relief reduced the relationship between a back's prior rushing advantage and his performance on the same handoffs by 0.021 yards per carry per yard of prior advantage. Half relief reduced it by 0.009. The estimates use all 32,510 original credited handoffs from 152 lead-back moves across eight held-out careers. Each move has equal weight. [Hosted replay and report](https://github.com/MPags02/sunday-personnel/actions/runs/48061054892)

| First-wrap rule | Incoming minus outgoing YPC | Change from released, 95% interval | Profile-gap slope per yard of prior advantage | Change from released, 95% interval |
| --- | ---: | ---: | ---: | ---: |
| Released | +0.2772 | — | +0.5108 | — |
| Full relief | +0.2683 | −0.0088 [−0.0216, −0.0001] | +0.4902 | −0.0206 [−0.0286, −0.0141] |
| Half relief | +0.2715 | −0.0056 [−0.0091, −0.0028] | +0.5015 | −0.0093 [−0.0113, −0.0070] |

The resolver substitutes the outgoing back's skills from his final handoff for that team in the previous season. Both profiles get the same call, formation, defense and draw. The released play alone advances the original career. The outcome is handoff yardage before later live-ball enforcement. Intervals resample entire careers. [Observer and reducer](https://github.com/MPags02/sunday-personnel/tree/4219198522b6bc2b752e34ceb793d4cf32d36e7c/Tools/Experiments/RushingCareerDrift)

| Career season | Replayed handoffs |
| ---: | ---: |
| 2 | 5,580 |
| 3 | 5,596 |
| 4 | 5,646 |
| 5 | 10,125 |
| 6 | 5,563 |

## Release decision

The relief has a small effect when both backs take the same snaps. In the full-career test, corrected club rushing spread moved by −0.007 YPC with full relief and +0.019 YPC with half relief, with both intervals including zero. Teams and backs also sorted into different transfer cohorts in each engine. Full relief raised season-five scoring by 0.686 points per club-game. Both variants stay out of the release queue. [Held-out career results](https://github.com/MPags02/sunday-personnel/blob/a739e6081bea84e979b1f169f6041fe433aecef8/Tools/Experiments/RushingCareerDrift/verified-held-out-wrap-results.md) [Transfer cohort reconciliation](https://github.com/MPags02/sunday-personnel/blob/d8df578c5ba6cf9a3581c839bdbbe139fced1318/Tools/Experiments/RushingCareerDrift/held-out-transfer-components-results.md)

## Verification

All three artifact digests matched. The archived reducer reproduced the hosted Markdown byte for byte. An independent calculation confirmed the exact transfer pin, complete carry counts, contact and long-gain bounds, and the paired estimates and intervals. Full relief changed at least one observed counter in 62 of the 152 moves. Half relief changed one in 46. [Replay artifacts](https://github.com/MPags02/sunday-personnel/actions/runs/48061054892#artifacts)

| Artifact | SHA-256 |
| --- | --- |
| 16169175777 | 5844992075061410fb721a9022c5bb37b0a30a44a896b93af36ff653b63618da |
| 16168847901 | 78f9ba7ad8838ea70d6b4b3c14e18a2950a51154ddc4dd8bea4f1eeef53bde36 |
| 16170350319 | d3074578a85c15c2a67f3fc476bc379aa8f84d43789465c3a70dd8e56b5789ea |
