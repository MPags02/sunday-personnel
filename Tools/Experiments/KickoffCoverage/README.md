# Kickoff coverage personnel

The [2025 play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp), [participation](https://github.com/nflverse/nflverse-data/releases/tag/pbp_participation) and [weekly rosters](https://github.com/nflverse/nflverse-data/releases/tag/weekly_rosters) are distributed by nflverse. FTN Data supplies 2025 participation, available via nflverse under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Run `python3 nfl.py` to regenerate the published counts. The asset hashes below identify the inputs for the snapshot.

| Asset | SHA-256 |
| --- | --- |
| play_by_play_2025.csv.gz | `c5d8ea60b5b9163a6db133a0a7a868fb4a325cda03a22e9e1cf620a6868ac280` |
| pbp_participation_2025.csv | `59069adfee7b0f464befba8a5e8be331e523633cc6a7ab403d37bcbcdfbe66ac` |
| roster_weekly_2025.csv.gz | `f3fbe6bb1b56a0f51c4b6d5793f8bc3b46da2d54c070572144b8771912eeaaec` |

The 2025 sample selects regular-season plays with a listed returner and return yards, and excludes descriptions identifying an onside kick or a safety restart. It identifies the coverage side by the listed kicker among eleven distinct participants, then maps the players' positions using the weekly roster for that club. Fullbacks and running backs share a group. The first credited tackler from the kicking club comes from the solo, primary-with-assist, or assist fields, in that order. Lineups and tackles describe different samples. Two of 2,076 ordinary returns lack a complete kicking lineup, and 16 have no credited tackle from the kicking club.

From the 2,074 complete coverage lineups, 1,334 had a running back or fullback and 446 had at least two. The usual game lineup reserves its last three slots for one receiver, one tight end and one edge defender. The game candidate allows healthy reserves from either side of the ball to compete for those three assignments, drawing from the club's depth chart and current workload.
