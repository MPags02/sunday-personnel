# When young quarterbacks gain ratings

Each engine covers 54 complete seasons and 14,688 games. Adjacent seasons require at least 200 official attempts in each year and an age of 22–24 in the second year. Film totals reconcile to every official passing line. The grades are true engine ratings.

| Release / cohort | Complete grades / qualifying pairs | Opening to regular-season close | Opening to retention | Retention to next opening | Opening to next opening | ANY/A change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Earlier release, All young qualifiers | 80 / 80 | +1.07 | +4.89 | +0.16 | +5.05 | +0.553 [+0.434, +0.702] |
| Earlier release, Same club, opening QB1 both years | 63 / 63 | +1.06 | +4.67 | +0.16 | +4.83 | +0.475 [+0.399, +0.592] |
| Earlier release, After a rookie year | 11 / 11 | +1.00 | +5.36 | +0.18 | +5.55 | +0.817 [+0.493, +1.343] |
| Earlier release, After a non-rookie year | 69 / 69 | +1.09 | +4.81 | +0.16 | +4.97 | +0.510 [+0.366, +0.670] |
| Current release, All young qualifiers | 101 / 101 | +0.97 | +4.71 | -0.02 | +4.69 | +0.533 [+0.410, +0.627] |
| Current release, Same club, opening QB1 both years | 73 / 73 | +0.90 | +4.44 | +0.00 | +4.44 | +0.424 [+0.328, +0.537] |
| Current release, After a rookie year | 15 / 15 | +1.33 | +6.40 | +0.27 | +6.67 | +0.585 [+0.316, +0.897] |
| Current release, After a non-rookie year | 86 / 86 | +0.91 | +4.42 | -0.07 | +4.35 | +0.524 [+0.356, +0.651] |

The closing grade includes temporary in-season development. At retention the engine restores the season-start skills before calculating annual development. The opening-to-close figure shows the preview and is excluded from the sum of the two next-opening changes.

| Current-release net grade gain | Pairs | ANY/A change | Pressure exposure contribution | Sacks per pressure contribution |
| --- | ---: | ---: | ---: | ---: |
| At most one point | 11 | -0.214 [-0.821, +0.522] | +0.149 pp | -0.235 pp |
| Two or three points | 25 | +0.464 [+0.310, +0.712] | -0.405 pp | -0.625 pp |
| At least four points | 65 | +0.687 [+0.442, +0.970] | -0.503 pp | -0.895 pp |

- All young qualifiers with complete grades: correlation of net grade gain and ANY/A change +0.232 across 101 pairs.
- Same-club opening starters: correlation of net grade gain and ANY/A change +0.210 across 73 pairs.

Brackets are 95% career-bootstrap intervals. The pressure columns partition the change in sack rate on charted dropbacks, including scrambles. The grade bins describe joint changes. The data follow actual club, opponent, roster and play-call changes through each season.

Reproduce from the six checked inputs in [the current release report](current-release-passer-results.md) with `python3 current-growth-stages.py EARLIER_DIRECTORY CURRENT_DIRECTORY`.
