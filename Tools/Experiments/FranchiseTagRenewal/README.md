# A guaranteed year before the franchise tag

Pacific Point could keep the same punter, Marcel Austin, for $7.200M on a one-year contract. It paid $8.272M and spent its franchise designation in the released game. The trial lets a club that has already chosen a funded tender first offer its own estimate for that year, fully guaranteed. The player makes his ordinary independent decision. A cheaper tender or a declined offer can still result in a tag. [Issue and actual contract receipts](https://github.com/MPags02/sunday-personnel/issues/167#issuecomment-7307185155) · [Decision change](https://github.com/MPags02/sunday-personnel/commit/6140434afcd2d00fc5cf806da06ea8a49c300dc2)

| Spring 2029 | Released game | Trial |
|---|---:|---:|
| Pacific P Marcel Austin, earned salary | $8.272M | $7.200M |
| Pacific’s designation | Austin | Unused |
| Austin, following regular season | 75 punts, 3,035 net yd | 73 punts, 2,898 net yd |
| Silver Basin P Everett Irving, earned salary | $8.244M | $7.200M |
| Irving, regular-season punts | 72 | 72 |
| OG Victor Ferguson, paid by | Granite Coast, $20.112M | Silver Basin, $17.778M tag |
| Ferguson, snaps | 1,062 | 1,010 |

Austin stayed with Pacific through all 17 games in both Windows careers. Pacific finished 10–7 and 11–6, respectively. The player, term, and paid dollars can be compared directly. Both clubs’ other offseason decisions and their opponents changed, so the season results measure what happened in these two careers.

## Eleven matched springs

Each trial started from the same saved retention state as its paired control. The original league used 152 tags over eleven springs. When evaluated at market opening, 107 of these players would accept a cheaper ordinary guaranteed year at the club's estimate. Actual settlements produced 85 such contracts, $303.751M lower in total. Another 43 players still received the identical tender, 23 took different terms, and Pacific WR Louis Garza entered free agency in 2032. Four clubs used the freed designation on a different incumbent. Other players and other teams could spend the money.

| All incumbent signings, eleven springs | Released game | Trial |
|---|---:|---:|
| Players signed | 1,613 | 1,619 |
| Annual face values | $26,195.267M | $26,158.604M |
| Guaranteed over all years | $33,397.867M | $33,429.457M |
| Franchise designations | 152 | 50 |

See [individual signed players and each market total](matched-springs.json) and [actual tenders compared with opening valuations](pre-negotiation-prices.tsv). One fictional league supplies all eleven matched springs. These are separate replays of its original states, so adding the differences does not simulate compounded future savings.

## Replay the two decisions

The [fixtures](fixtures/manifest.json) are complete fictional retention saves. They are compressed with XZ; the script uses Python’s standard library, checks the original bytes against SHA-256, and loads a disposable copy. It invokes the normal Windows game engine without opening the desktop client.

From this directory run each command with the released engine and again with the candidate engine. The first replay accepts the first management job if the previous GM was dismissed, opens free agency, reopens the result, and follows Pacific and Silver Basin through the next season. The second separately loads Silver Basin WR Ellis Ellington's pending second designation four times.

```powershell
python -B replay.py "C:/path/to/PersonnelEngine.exe" --follow
python -B replay.py "C:/path/to/PersonnelEngine.exe" --human
```

Ellington accepted the $22.176M designation. Before designation he also accepted a one-year $18.480M fully guaranteed salary and a $15.000M salary with $7.500M guaranteed. Offering $750k with zero guaranteed produced a three-year counter for $15.400M per year, $33.264M guaranteed. All four checks reopen their saves and report whether the designation was used.

## Rebuild the cohort

The source game for seed 88367 was `7cd4e78`. The paired Windows executables were built from `79e854a7` and `6140434a`. Generate the initial eleven years on the source version; replaying the same seed on later football code can yield different seasons and personnel. The output directory must be new.

```powershell
python -B generate_springs.py "C:/path/to/source/PersonnelEngine.exe" "C:/scratch/original-88367"
python -B replay.py "C:/path/to/test/PersonnelEngine.exe" --retention "C:/scratch/original-88367/2028-retention/<generated-id>.career"
```

The optional native `screen_opening_prices.swift` diagnostic reads the generated retention and season-end checkpoints. Compile against an optimized testable PersonnelCore built from the source game, then pass the generated directory and optional last spring. Its columns match the TSV. It looks up actual settled tags first, requires the same prior rights owner and exact tender price, then evaluates an ordinary contract using only information available at the earlier spring. The later season statistics never enter that valuation.

## Five consecutive seasons

A second test starts both careers at Pacific’s 2029 spring and lets every result stand through 2033. The released league used 15, 14, 11, 12 and 15 designations. The trial used 6, 9, 5, 2 and 3. The 32-team NFL used eight in 2024, two in 2025 and three in 2026, counting franchise designations only. These recent figures provide context for the scale of the change. [NFL 2024](https://www.nfl.com/news/2024-nfl-franchise-tag-tracker-latest-tag-news-on-deadline-day) · [NFL 2025](https://media.nfl.com/football-information/2025/news/franchise-players-named) · [NFL 2026](https://media.nfl.com/football-information/2026/news/franchise-and-transition-players-named)

Austin moved to Mill Creek in 2030 in the released game and punted for that club for four seasons. In the trial he and Pacific agreed on three years at $7.519M annually in 2030, $11.278M guaranteed. He punted 61, 75 and 67 times over the deal. He then signed for another two years at $7.280M per year with $7.280M guaranteed. Teams, clubs’ finances and future draft classes naturally diverge after the first change.

```powershell
python -B continuous.py "C:/path/to/PersonnelEngine.exe" --seasons 5
```

The [continuous receipts](continuous-results.json) list each designation, the player’s year-end employer and snaps, and the position prices frozen in each spring.
