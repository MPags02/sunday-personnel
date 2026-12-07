# Compact league game-log experiment

The indexed stat stream took 729,168 bytes against 1,663,202 bytes for the same isolated LZ4-compressed league game-log sections, a 56.2% reduction. The four fixtures contain five completed seasons, 1,360 games, and 275,675 stat values including 623 negative values. After compression, every restored archive matched the original fixtures, club and player IDs, scores and stat values.

| Bundled career | Games | Current bytes | Re-encoded season bytes | Canonical counts bytes | Indexed counts bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| review-731 | 544 | 676,820 | 682,624 | 638,231 | 300,297 |
| week2-918 | 272 | 329,092 | 331,964 | 309,487 | 143,299 |
| week1-650 | 272 | 328,962 | 331,847 | 307,249 | 142,751 |
| week1-72431 | 272 | 328,328 | 331,209 | 307,880 | 142,821 |
| **Total** | **1,360** | **1,663,202** | **1,677,644** | **1,562,847** | **729,168** |

The trial retains the current game metadata. Each season supplies a sorted stat-name table. Each game uses its existing two roster lists, with sparse stat entries stored by player index. Signed integers preserve negative yardage. The canonical plist keeps each count dictionary readable by existing readers. Re-encoding the season without changing the count dictionaries provides its comparison. The compact stream requires an explicit new reader and a versioned save migration.

The four inputs are bundled version-one careers from `bf4a05a5`. The experiment wraps the isolated game-log pages in a binary plist and uses the same raw Apple LZ4 algorithm as the current save vault. The table measures the section. A complete migration, age-30 save size, open time and selected-season read time remain to be measured.

Run the comparison on macOS with Apple Compression available.

```sh
python3 Tools/Experiments/CompactLeagueGameLogs/compare.py bf4a05a5ae8acc566ae318c03f2370184f01907f
```
