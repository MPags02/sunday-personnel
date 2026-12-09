# The annual running-back aging fix over 16 seasons

Eight paired 16-season careers compare exact public `cc15086c` with `fa5aeff91`, the existing patch that removes duplicate annual wear for backs with an aging ceiling. Each arm covers 34,816 regular-season games. Every season-one result matched before the first annual review.

| Season | Measure | Released | Age once | Paired change [95% interval] |
| ---: | --- | ---: | ---: | ---: |
| 1 | Designed-run yards per carry | 3.984 | 3.984 | +0.000 [+0.000, +0.000] |
| 6 | Designed-run yards per carry | 3.733 | 3.579 | −0.154 [−0.228, −0.071] |
| 6 | Bottom-eight club RB handoff yards per carry | 2.911 | 2.810 | −0.102 [−0.188, +0.001] |
| 16 | Designed-run yards per carry | 3.446 | 3.507 | +0.062 [−0.109, +0.226] |
| 16 | 80+ backs on opening rosters | 7.500 | 8.500 | +1.000 [−1.125, +2.875] |
| 16 | 80+ backs aged 30 or older on opening rosters | 0.875 | 0.250 | −0.625 [−1.250, −0.125] |

The age-only patch made the season-six rushing decline larger on current main. At year 16 the rushing change was smaller and uncertain, and fewer 80+ backs were 30 or older. Leave the standalone patch held for [#381](https://github.com/MPags02/sunday-personnel/issues/381). The result covers this exact two-file trial. Claude’s separate retirement and development changes require their own full release check if combined with it.

## Verification

All 32 selected aging, development and unchanged pressure tests passed. The checksum-verified eight ledger archives regenerated the hosted report byte for byte. An independent calculation reproduced the three designed-run endpoints. The observer matched 272 official fixtures per season, verified the full season-one controls, and repeated the first complete career in both arms. [Run and complete table](https://github.com/MPags02/sunday-personnel/actions/runs/48159346576)

| Evidence | Artifact ID | ZIP SHA-256 |
| --- | ---: | --- |
| Released, first | 16221138675 | `7c901efaf10401f25dbe38fd3ebcd0923c36cb4d4c0598f590da16a570540218` |
| Released, second | 16217179443 | `8e3a58f925242f56ce0bce648a39402bb1eea263b5bec2bcdf64647d2413444a` |
| Released, third | 16220760905 | `1c63a8fef449558a35d04b2c30d10783907e8c7276b943f1b937d919afaa1385` |
| Released, fourth | 16217568978 | `a8970d5d5823f4d8c657604303502ab66378807238dcc80d0bd4f3144b22f44c` |
| Age once, first | 16221962038 | `6c31be36567b56667eec2caa44d074721f53d91f8d3712219491b256aa1dbce9` |
| Age once, second | 16221115819 | `189b52a43dc7dc1a912b21d3c0303704ff7673e8c0b7462c563189915329b77a` |
| Age once, third | 16220288163 | `892a569168abd5e3138a04d78344bacfeaace78f45f2e416e3333aef5e840ab2` |
| Age once, fourth | 16217733564 | `6f63fe327f6b0a733dce6132c7a861ca629436378312141f15d47e072d097634` |
| Hosted report | 16221598444 | `404064c58b4d9aca6ff212e8bf8cdd7ff2f5be4b34bc175dab2d299ac567d693` |
