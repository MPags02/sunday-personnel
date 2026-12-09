# Verified V8 live fields after a warm autosave

This Apple Silicon run advanced and saved one generated career from week one to week two at seasons 1 and 30. It used the published V8 core at `cc15086c603c88d298134cbd072ed758abab039e` and the scratch observer at `c3290d5392c51e2c537050b5cc9738627ce732d8`. The probe reopened the full advanced career and compared the previous primary and backup hashes for both checkpoints. Both checks passed. [Apple job 147998259385](https://github.com/MPags02/sunday-personnel/actions/runs/48214353837/job/147998259385)

The live payload grew from 4,902,996 to 6,884,505 bytes. The independently encoded `market` was the largest and fastest-growing field in the two samples. It grew from 1,313,206 to 3,032,970 bytes. The next largest increases were `unsignedSeasons` at 389,602 bytes and `history` at 280,069 bytes. The comparison identifies candidates for profiling. It cannot identify which entries inside `market` grow or explain the save-window memory peak.

The compact artifact contains the two measurements and the original field table. The archive checksum, backup hashes and arithmetic for all 41 rows were verified independently. The generated career files were discarded on the runner. [Artifact 16264700814](https://github.com/MPags02/sunday-personnel/actions/runs/48214353837/artifacts/16264700814)

Archive SHA-256 `3e7e098073446594faab667a5047edf5ba03eb5791c363c9baad4e5bf62f9fc5`.

## Original field table

Original live payload sizes were 4,902,996 and 6,884,505 bytes.
Each field is re-encoded separately with its key in a binary plist. Independent sizes include
plist overhead and do not share the original object table. They describe serialized data,
and cannot be added or used as memory or timing estimates. A dash marks an absent field.

| Field | Season 1 bytes | Season 30 bytes | Change in bytes |
| --- | ---: | ---: | ---: |
| `market` | 1,313,206 | 3,032,970 | +1,719,764 |
| `clubs` | 557,518 | 544,038 | -13,480 |
| `preseasonStatistics` | 577,935 | 539,644 | -38,291 |
| `teamStatistics` | 399,412 | 406,716 | +7,304 |
| `statistics` | 399,023 | 406,147 | +7,124 |
| `unsignedSeasons` | 2,977 | 392,579 | +389,602 |
| `history` | 9,788 | 289,857 | +280,069 |
| `draftArchive` | 189,770 | 186,605 | -3,165 |
| `draft` | 174,765 | 175,880 | +1,115 |
| `honorRolls` | 6,698 | 171,242 | +164,544 |
| `staffOffice` | 30,717 | 136,956 | +106,239 |
| `injuriesByPlayer` | 53,546 | 113,240 | +59,694 |
| `latestGame` | 101,695 | 112,124 | +10,429 |
| `openingDepthReports` | 47,799 | 58,927 | +11,128 |
| `leagueGameStats` | 42,709 | 49,190 | +6,481 |
| `rivalPracticeReads` | 15,965 | 43,804 | +27,839 |
| `seasonInstruction` | 38,479 | 43,267 | +4,788 |
| `hallOfFame` | 103 | 38,084 | +37,981 |
| `filmArchive` | 38,051 | 36,448 | -1,603 |
| `pickRights` | 14,355 | 14,355 | +0 |
| `callFilm` | 13,664 | 13,728 | +64 |
| `lastExhibitionWork` | — | 12,958 | +12,958 |
| `schedule` | 7,058 | 7,058 | +0 |
| `rookieOptionSnaps` | 967 | 5,503 | +4,536 |
| `offices` | 2,875 | 4,220 | +1,345 |
| `honors` | 261 | 3,916 | +3,655 |
| `campReport` | 5,135 | 3,613 | -1,522 |
| `id` | 88 | 88 | +0 |
| `rookieOptionTrackingYear` | 76 | 76 | +0 |
| `random` | 81 | 73 | -8 |
| `developmentSeed` | 67 | 67 | +0 |
| `leagueGameSeasons` | 67 | 67 | +0 |
| `otherPlayoffBooks` | 67 | 67 | +0 |
| `campGamesPlayed` | 66 | 66 | +0 |
| `emergencyID` | 63 | 63 | +0 |
| `tradeInbox` | 58 | 58 | +0 |
| `userClub` | 57 | 57 | +0 |
| `openings` | 56 | 56 | +0 |
| `retirees` | 56 | 56 | +0 |
| `year` | 54 | 54 | +0 |
| `week` | 53 | 53 | +0 |
