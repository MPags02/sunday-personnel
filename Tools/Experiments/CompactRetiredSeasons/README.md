# Indexed retired-player season records

Three bundled careers from 549f3b67 supplied 296 filed player records and 364 player seasons. The indexed representation reduced the modeled retired-history section from 149,557 to 63,994 LZ4 bytes, a 57.2% reduction. The two 731 saves are different checkpoints of one career.

| Bundled career | Player records | Player seasons | Current layout, bytes | Indexed layout, bytes |
| --- | ---: | ---: | ---: | ---: |
| review-731 | 64 | 64 | 26,697 | 12,217 |
| camp-731 | 173 | 241 | 97,155 | 39,537 |
| week2-918 | 59 | 59 | 25,705 | 12,240 |
| **Total** | **296** | **364** | **149,557** | **63,994** |

The control recreates the existing two-level binary plist layout with Python's plist writer. It includes the original player index, first and last years, optional name and position, and separate encoded seasons for each player. The trial retains that index and metadata. It replaces dictionary field names inside each player's bytes with indices into one shared field table and encodes integers as signed variable-length values. Each player record can be decoded independently with that table. Arrays retain their order and float payloads retain their 64-bit representation.

Each independent player decode regenerated the control record's exact plist bytes. The sample includes 370 floating-point values and records with optional development, scheme, usage and film fields. Both outer sections used Apple's raw LZ4 algorithm and verified the exact expanded bytes. Input hashes and exact section sizes are in [results.json](results.json).

These are section estimates from early-career fixtures. A production decision needs an exact Swift comparison on older saves, with full-file size, initial migration, warm save, cold open, individual player lookup and backup recovery. The retired-history page took 14.07 MB in the [published season-30 V8 measurement](https://github.com/MPags02/sunday-personnel/actions/runs/47828739652/job/146661729751).

Run the experiment on macOS with Apple's Compression library available.

```sh
python3 Tools/Experiments/CompactRetiredSeasons/compare.py 549f3b676ce03cef66d050738b987ead2813ca50
```

The hosted checkpoint workflow opens the actual filed retired-history page from the released Swift writer, compares the shared field table, and uses the same Swift player-history reader to verify each restored player and archive index entry. It generates ages 1, 15 and 30 in temporary storage and uploads only section sizes, counts and checkpoint digests.
