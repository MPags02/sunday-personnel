# Kicker quality through roster decisions

[Three-season audit](https://github.com/MPags02/sunday-personnel/actions/runs/47484464982) follows eight leagues per engine on public `fb89b85b8f30fab00b47c0d07175c78bc2b88bc9` and Claude's projected #251 (`c415209656dc2c8b6f0c8479464671609f79fcd5`) with the same seeds and roster stages. Each arm charts 6,528 regular-season games, excluding the user's team from the roster and kicking summaries. [Counts by scouting read, technique, and distance](career-results.json)

| Opening-day starter measure in Season 1 | Released | #251 projection |
| --- | ---: | ---: |
| Kicker technique below 65 | 68 of 248 | 91 of 248 |
| Lowest and highest technique | 40–99 | 36–96 |
| Clubs carrying a second kicker | 0 | 0 |
| Weak starters with a free agent the club scouts at least four accuracy points better | 62 of 68 | 79 of 91 |

The technique measure marks the lower tail for study. It is separate from the game's roster eligibility rules. The replacement comparison averages the same 35-, 45- and 55-yard kicks using that club's read of each player. It does not count the same free agent as available after another club signs him.

By the opening of the third season, the lower tail had fallen to 12 healthy starters on the released engine and 42 on the projection. The club can replace a lone kicker through a conditional signing already. The small follow-up checks whether the clubs with a better player available are losing those options to the funded offer rules, competing upgrades or other bidders. It compares the full position search with a kicker-only search on the same roster and records the actual Week 1 transaction. No market or kicking code is changed in the audit.

## Opening market funnel

The [Week 1 replay](https://github.com/MPags02/sunday-personnel/actions/runs/47485311486) follows the same eight seeds. For each rival club whose first healthy kicker had technique below 65, it compares the actual shortlist with what the same cap, contract, and agent rules produce when the available players are filtered to kickers. Staff estimated accuracy is the mean modeled probability at 35, 45 and 55 yards.

| Week 1 outcome | Released engine | Projected #251 |
| --- | ---: | ---: |
| Opening starters below 65 technique | 68 | 91 |
| Eligible for a same-position replacement | 68 | 91 |
| Scouted a free agent at least 4 points more accurate | 62 | 79 |
| Also had at least one such scouted option by actual skill | 58 | 74 |
| Produced a kicker bid when reviewing kickers alone | 51 | 73 |
| Kept a kicker bid in the full market | 8 | 11 |
| Lost its kicker bid to another position | 43 | 62 |
| Signed an opening free agent and replaced the starter | 5 | 5 |

Each opening league carried five healthy free-agent kickers. Several clubs could pursue the same kicker. The matched and held-out splits and source artifact hashes are in [opening-results.json](opening-results.json). A viable replacement was usually available to scout and a legal same-position release was available for every audited club. Most prospective bids disappeared when other starting jobs competed for the club's three choices. A bigger shortlist alone cannot give those clubs separate players when they are bidding against one another.
