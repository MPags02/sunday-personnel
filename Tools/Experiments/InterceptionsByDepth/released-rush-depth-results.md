# Interception depth before and after the released rush update

Both releases cover the same six opening-roster calendars and 1,632 regular-season games.
The NFL reference covers the four complete seasons already checked into the audit.

| Release | Official attempts | Official picks | Picks per game |
| --- | ---: | ---: | ---: |
| Before #572 | 100,819 | 1,581 | 0.969 |
| After #572 | 102,997 | 2,221 | 1.361 |

| Air yards | Before #572, INT / targets | After #572, INT / targets | NFL, INT / targets |
| --- | ---: | ---: | ---: |
| behind line | 181 / 15,774 (1.15%) | 147 / 13,793 (1.07%) | 92 / 12,125 (0.76%) |
| 0-9 | 667 / 64,240 (1.04%) | 586 / 53,021 (1.11%) | 489 / 34,097 (1.43%) |
| 10-19 | 349 / 10,432 (3.35%) | 751 / 21,598 (3.48%) | 520 / 14,231 (3.65%) |
| 20+ | 384 / 7,171 (5.35%) | 737 / 11,937 (6.17%) | 480 / 7,958 (6.03%) |

| Source | Targets below 10 | Named interceptions below 10 | Charted interceptions with return yards below 10 |
| --- | ---: | ---: | ---: |
| Before #572 | 81.97% | 53.64% | 55.28% |
| After #572 | 66.58% | 33.00% | 34.90% |
| NFL | 67.57% | 36.75% | n/a |

Before #572 recorded 0 unseen uncharted short marker interceptions and 0 official interceptions without both a charted depth and a named target.

After #572 recorded 0 unseen uncharted short marker interceptions and 0 official interceptions without both a charted depth and a named target.

| Counterfactual for short share of named picks | Share |
| --- | ---: |
| Current target mix and NFL risk | 36.43% |
| NFL target mix and current risk | 33.91% |

| Throw type below 10 air yards | Before #572, INT / targets | After #572, INT / targets | Current share of short targets |
| --- | ---: | ---: | ---: |
| first read | 439 / 49,318 (0.89%) | 361 / 37,030 (0.97%) | 55.42% |
| outlet | 193 / 14,963 (1.29%) | 175 / 15,985 (1.09%) | 23.92% |
| screen | 156 / 11,944 (1.31%) | 150 / 10,938 (1.37%) | 16.37% |
| second read | 60 / 3,789 (1.58%) | 47 / 2,861 (1.64%) | 4.28% |

The two rate substitutions are descriptive comparisons. Read groups describe engine charting and can differ in coverage and field position.

Before `7b2b0ee4ea22811c3aadb30e58bcb6fee36d6c6e`. After `88a531fe2d02884e783fdb666591e8027f261b65`.

## Returned interceptions by depth

The issue's original returned-pick benchmark uses the 2021–25 sample. The named-target tables above use the pinned 2022–25 sample. [Issue #306](https://github.com/MPags02/sunday-personnel/issues/306)

| Air yards | Before #572 | After #572 | Original NFL sample |
| --- | ---: | ---: | ---: |
| behind line | 181 (12.03%) | 147 (7.13%) | 6.6% |
| 0-9 | 651 (43.26%) | 573 (27.78%) | 30.7% |
| 10-19 | 331 (21.99%) | 700 (33.93%) | 32.0% |
| 20+ | 342 (22.72%) | 643 (31.17%) | 30.7% |

The short share fell in all six paired calendars. The combined returned-pick share below ten air yards fell from 55.28% to 34.90%. The issue's NFL sample has a 37.3% short share.

Applying the earlier per-depth interception rates to the newer target mix gives a 34.23% short share of named picks. Applying the newer per-depth rates to the earlier target mix gives 52.16%. This comparison points to target depth as the main lever in the observed improvement.

The visibility fix had already eliminated unseen, uncharted short marker interceptions. Both releases in this replay retain that behavior. The published rush and route update resolves the short-pick skew measured in this issue.

## Verification

Both replay arms reconciled 1,632 games to official quarterback interceptions. All six fixture lists and opening roster orders matched, and each arm reproduced its first calendar byte for byte. All three downloaded SHA-256 digests matched. The pinned reducer reproduced the hosted summary byte for byte. The returned-pick rows above were calculated separately from the per-calendar counters. [Hosted replay and report](https://github.com/MPags02/sunday-personnel/actions/runs/48239898700/job/148086803217)

| Artifact | ID | ZIP SHA-256 |
| --- | ---: | --- |
| Before | 16254298086 | `4875d8883d29d1ae43ec95d772cf250129e3c5e36dc157a54b80f1733e64ad53` |
| After | 16253113696 | `c2a0874cc4836aef659630ec7cab34cd9235744ac34f0918447c67a2a2e0358c` |
| Summary | 16254392915 | `e21e990ff3481bc043ef11e11333095c571cbd41ba94ec7534c7a4e62bb8a586` |
