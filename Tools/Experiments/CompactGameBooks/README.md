# Lossless archived box-score encoding

The indexed player-line layout took 18,584,343 bytes against 18,902,685 for the original game books in the same isolated LZ4-compressed sections, a 1.7% reduction. A canonical re-encoding of the original plist took 19,339,392 bytes.

The four bundled saves supplied 1,140 featured books from completed seasons and 12 completed playoff games from the current season. Every book round-tripped with its match metadata and original decoded payload, including 102,607 player lines, 538 negative values, 338 fractional values and 5,237 sack plays.

| Bundled career | Books | Original bytes | Canonical plist | Inline plist | Indexed player lines |
| --- | ---: | ---: | ---: | ---: | ---: |
| review-731 | 297 | 4,905,827 | 5,027,760 | 5,382,974 | 4,824,192 |
| week2-918 | 285 | 4,720,736 | 4,829,473 | 5,177,250 | 4,641,773 |
| week1-650 | 285 | 4,636,063 | 4,741,904 | 5,113,371 | 4,558,921 |
| week1-72431 | 285 | 4,640,059 | 4,740,255 | 5,089,219 | 4,559,457 |
| **Total** | **1,152** | **18,902,685** | **19,339,392** | **20,762,814** | **18,584,343** |

The indexed layout stores a common field table and uses bit masks to distinguish missing and zero values. Integer data retains its sign, doubles retain their binary representation, and nested lines stay in their original property-list form. Each encoded book remains a separate byte payload. The inline layout is a size comparison that decodes the books with their section.

The measurements use the same Apple raw LZ4 policy as the game-log experiment. They include wrapper and match metadata, plus all original totals, names, optional fields and sack clips. They exclude highlight film and the rest of the complete V8 season vault. The legacy saves provide an initial fit check. A new save format would need a matched 30-season test of complete file size, migration and individual book reads.

The [per-fixture results](bundled-results.json) include the committed fixture hashes. Reproduce the comparison on macOS with the following command from the repository root.

```sh
python3 Tools/Experiments/CompactGameBooks/compare.py 549f3b676ce03cef66d050738b987ead2813ca50
```
