# Quarterback development and consistency after the personnel release

Each engine covers six seeded careers and 14,688 games. Pairing matches the career seeds and uses the same eligibility rules. Individual fixtures and qualifying players can change between engine revisions.

| Measure | Earlier release | Current release | Earlier count | Current count |
| --- | ---: | ---: | ---: | ---: |
| ANY/A gain at ages 22–24 | +0.553 | +0.533 | 80 | 101 |
| ANY/A gain at ages 22–24, same club and opening QB1 | +0.475 | +0.424 | 63 | 73 |
| Mean yearly completion-rate standard deviation (points) | +5.486 | +5.556 | 54 | 54 |
| Adjacent ANY/A correlation | +0.606 | +0.498 | 1156 | 1152 |

| Young passer charted sack-rate change | Earlier release (points) | Current release (points) |
| --- | ---: | ---: |
| Whole change | -0.973 | -1.164 |
| Change in pressure exposure | -0.292 | -0.408 |
| Sacks per pressure | -0.680 | -0.756 |
| Outcomes on clean dropbacks | +0.000 | +0.000 |

Complete pressure partitions cover 80 earlier pairs and 101 current pairs.
Opening depth is unavailable in 0 earlier pairs and 8 current pairs. These pairs remain in the full sample.

| Career seed | Earlier young pairs | Earlier ANY/A gain | Current young pairs | Current ANY/A gain |
| --- | ---: | ---: | ---: | ---: |
| 39011 | 6 | +0.857 | 29 | +0.630 |
| 39013 | 19 | +0.516 | 14 | +0.622 |
| 39017 | 14 | +0.598 | 19 | +0.489 |
| 39019 | 12 | +0.824 | 13 | +0.708 |
| 39023 | 17 | +0.347 | 9 | +0.291 |
| 39029 | 12 | +0.426 | 17 | +0.341 |

The earlier film was recorded in run 47663100979. Current engine 26b041c2 reuses the identical observer on the six original seeds. Each replay job completed successfully, and the first seed repeated byte for byte. The original reducer expected every qualifying passer to have an opening depth. The corrected reducer keeps those passers in the overall results and requires a recorded slot of 1 in both years for the opening-QB1 subset. All six ZIP digests were verified before the complete film totals were reconciled.
[Current replay jobs](https://github.com/MPags02/sunday-personnel/actions/runs/48003071911)

| Artifact | Artifact ID | ZIP SHA-256 |
| --- | ---: | --- |
| released-passer-pressure-first | 15994211746 | 138fb386db5ec49fb2f8b9ad745b84f3915bab445c155cf055e4a5c8bd9a5be6 |
| released-passer-pressure-second | 15993343697 | 933ccb6c9f2dbb79868284d75a1a59cad14b07def468e9c044cd934c29a7bfce |
| released-passer-pressure-third | 15993634236 | 46ce6be83e87b8f65303c68c9392bdca093256bb6022007bdd7d84d1a7233ef9 |
| current-passer-pressure-first | 16142907101 | fdc79d0f0d8f40228e5a7136905fd5dc9fb5541e76b62b908b3ca509b968f3ae |
| current-passer-pressure-second | 16141729364 | 2dd54eabc6984d6153f00f3249901cf96610493abf8958ce3a2c1e87f4817b1d |
| current-passer-pressure-third | 16143828338 | 355ffe83c4bdfb47d3eeed8c9acd874413de773fe6fadefa52bbb3f1a07575cf |
