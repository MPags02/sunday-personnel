# Signing reports retained in warm V8 saves

The Apple Silicon run reopened the same season-one and season-30 careers used in the earlier market measurement. It verified both logical career hashes and each backup against the preceding primary. Its live-field table matches the earlier report byte for byte. [Hosted check](https://github.com/MPags02/sunday-personnel/actions/runs/48296423852/job/148276932198)

| Warm-save observation | Season 1 | Season 30 |
| --- | ---: | ---: |
| Signing reports in the career | 381 | 5,010 |
| Reports older than last season for players still in the live pool | 0 | 583 |
| Reports older than last season for players outside the live pool | 0 | 4,052 |
| Current or prior-season reports for players outside the live pool | 6 | 8 |
| Reports kept in the live partition | 381 | 958 |

The proposed partition preserves every report and separates 80.9% at season 30. The live pool includes active rosters, injured reserve, practice squads, waivers and free agents. The 583 older reports for live players show why filtering by year alone would be too broad.

| Season-30 binary plist re-encoding | Bytes | Objects |
| --- | ---: | ---: |
| Complete live payload with all reports | 8,751,946 | 230,411 |
| Live payload with the retained reports | 8,108,975 | 213,512 |
| Older outside-pool reports encoded separately | 478,679 | 21,997 |
| Net byte reduction across both payloads | 164,292 | |

The live payload would have 642,971 fewer bytes and 16,899 fewer objects before opening the separate report data. The standalone market encoding falls by 1,532,910 bytes because its object references narrow from four bytes to two. The complete live payload still uses four-byte references. The complete re-encoding estimates describe the partition, with the actual warm-save file format and memory effects still to be measured on Apple.

A V11-based prototype can store the old outside-pool reports in the checked archive and resolve historical reports by player ID. The current live reads used for roster eligibility, bidding, trade quotes and option decisions should stay backed by the live dictionary. A player who returns to the live pool must regain access to his earlier report, and the signing notice should compare new signings without opening the older archive. Measure the actual Apple warm save, reopen time and peak memory before selecting a release format.

The [partition archive](https://github.com/MPags02/sunday-personnel/actions/runs/48296423852/artifacts/16296085661) and [earlier independent market archive](https://github.com/MPags02/sunday-personnel/actions/runs/48265122668/artifacts/16279527601) passed SHA-256 checks. The archive contains the four compact outputs. Independently reconciled the season, membership and age totals and the whole-payload and standalone-market byte differences.
