# Who takes a poached playcaller’s job?

A 12-season Windows career and 13 saved springs from three other careers produced 66 rival OC or DC appointments. Each experiment replayed the same 25 entering saves on the ordinary Windows calendar. The user accepted the first offered front-office job, made normal first-listed draft selections and advanced through the full offseason. Each hiring result was reopened before play continued. All 66 jobs had a funded hire. Ten were subordinate offensive jobs under head coaches who retained the playcalling.

| Rival search | Hires above the cheapest willing candidate | Median extra annual pay | Different hires relative to the released calendar |
| --- | ---: | ---: | ---: |
| Released game | 0 / 66 | — | — |
| Affordable improvement in teaching, adaptability and familiarity | 25 / 66 | $225K | 32 |
| Spend for the installed scheme with at least half a returning unit | 6 / 66 | $199.5K | 7 |

A club that hires somebody removes him from the other clubs’ lists. This explains why the number of changed jobs exceeds the number of premiums. Both experiments kept all 10 non-calling vacancies at the minimum. Existing staff payroll limits and human approval paths still applied. [Released game](https://github.com/MPags02/sunday-personnel/commit/7cd4e78de51b0c71c3732106dd36c3389678c77d) · [First experiment](https://github.com/MPags02/sunday-personnel/commit/81e50886d2f446813b4c22a4a81cb90399d61d24) · [Narrower experiment](https://github.com/MPags02/sunday-personnel/commit/25d3d1ca360db6b308247d721e2499022beee897)

## All six premiums in the narrower experiment

The season in the first column was the one just completed when the coordinator left. The margin compares the candidate with the cheaper hire across the following 17 real opponents. Both coaches get the same weekly roster, injuries, opponent, familiarity, home field and 24 shared draws per game. Each still makes his own game plan. The interval resamples whole fixtures. The last column gives the two separate ordinary careers after all roster and league decisions had played out.

| Prior season and club | Cheapest caller → hired caller | Added pay | Signed players’ snaps in the hired scheme | Paired margin/game, 95% fixture interval | Next-year record, cheapest → hired |
| --- | --- | ---: | ---: | --- | --- |
| 2026 Piedmont, 84217 | Keane Robinson → Sean Evans | $416K | 10,802 | +3.93 (+2.27, +5.44) | 9–7–1 → 7–10 |
| 2028 Port Union, 72843 | Luis Davis → George López | $78K | 8,483 | +1.72 (+0.10, +3.28) | 12–5 → 9–6–2 |
| 2027 Bayou Port, 84217 | Abel Martin → Gregory Liu | $321K | 9,281 | −1.43 (−2.67, −0.29) | 9–8 → 10–5–2 |
| 2032 Laurel City, 88367 | Gregory Caldwell → Desmond Graham | $43K | 7,698 | +0.50 (−0.51, +1.60) | 10–7 → 6–11 |
| 2034 Fox River, 88367 | Casey Russell → Heath Duncan | $70K | 8,469 | +0.01 (−1.41, +1.52) | 10–7 → 7–10 |
| 2035 Silver Basin, 88367 | Trevor Thompson → Esteban Ferguson | $563K | 7,763 | +0.73 (−0.78, +2.26) | 2–15 → 10–7 |

Piedmont’s Sean Evans kept max protection for $1.906M with $4.253M available for the job. Returning QB Simon Moore threw for 3,972 yards on 512 attempts in the original calendar and 2,634 on 345 in the alternate. Keeping the players fixed favored Evans; retention, injuries and division results also influenced the ordinary seasons. At Port Union, Rowan Ellis took 36 sacks on 404 attempts for Davis and 24 on 475 attempts for López in the two ordinary calendars.

Fox River’s Heath Duncan had worked the club’s actual defensive coordinator job. At the time of the search he had 170 regular-season games on coaching staffs. He accepted coordinator pay of $1.898M to return. Russell quoted $1.828M as a first-time coordinator. Neither the small extra payroll nor the reunion demonstrated a clear margin advantage. Bayou’s split-safeties continuity came at a real price. The defense it preserved had ranked 27th in points allowed in the prior season. Both proposals remain experiments. These six trades in salary and fit belong to the studied leagues. They do not establish transferable hiring weights.

## Contrasting decisions

* Head coach Hugo Dixon called the offense at Lake City in the 2028 file. Former OC Kareem Walden would return for $1.655M after 68 regular-season games on staffs. Both experiments hired $1.404M Damian Ibrahim for the subordinate OC job. The ordinary careers repeated Lake City’s 9–8 finish and 427–419 scoring totals.
* The broader experiment bought José Cameron’s max-protection philosophy for Fox River in the 2026 file. He cost $312K more than spread caller Ellis Berry. It finished 12–4–1 against the original 5–12, yet the fixed-roster comparison favored Berry by 2.84 margin points per game (1.56 to 4.38). The narrower experiment retained the cheaper switch away from the departing wide-zone coach.
* Three defensive jobs opened in order in the 2030 file for 72843. The released choices were Eli Patel, Aaron Cameron and Sebastian Malone. In the broader experiment the order became Malone, Patel and Cameron. Lake City’s cheaper fallback reduced its paired margin by 1.75/game (0.53 to 3.14). The narrower experiment repeated the three original hires. Each candidate joined only one staff.
* The two Silver Basin candidates in the broader trial both ran max protection. Spending $589K more for first-time Alonzo Delgado over former coach Trevor Thompson, who had 153 staff games, produced +0.39/game (−0.97 to +1.69). The narrower trial instead bought Ferguson’s actual returning system.
* NFL clubs supply examples of both directions. Seattle kept its established offensive architecture after its coordinator took a head job and had previously changed coaches over a difference in offensive philosophy. Robert Saleh described San Francisco as the only club where he considered another coordinator role. These are examples of decision factors, not observed NFL staff salary weights. [Seattle on continuity](https://www.seahawks.com/news/mike-macdonald-on-new-seahawks-offensive-coordinator-brian-fleury-it-felt-like-he-was-one-of-us) · [Seattle on changing direction](https://www.seahawks.com/news/seahawks-coach-mike-macdonald-on-offensive-coordinator-change-and-what-s-next-in-that-process) · [San Francisco on Saleh’s return](https://www.49ers.com/news/then-and-now-robert-saleh-returns-to-49ers-with-a-new-perspective)

## Reproduce

Run `python -B check.py` in this folder to verify funded offers and recompute all field comparisons from the receipts. The dated sources in the table above build each Windows engine and Swift library. Seed 88367 was played from a new career on `7cd4e78` for 12 seasons. The earlier 51671 and 72843 careers were generated for five seasons each, and 84217 for three, on `50ee53d`. Each archived pre-retention state was then reopened on the released and experimental engines.

```text
python -B ../collect_reviews.py path/to/PersonnelEngine.exe 88367 12 original88367
python -B hiring.py --engine path/to/PersonnelEngine.exe --opening original88367/2034-review/<career-id>.career --club 3 --follow
```

The report includes each real shortlist and source-club budget in the hiring order. The subsequent season uses one completed market, six bidding rounds, the draft, the three exhibitions and the regular season. Returning-player totals use that team’s own regular-season stat line. The original and experimental programs advance independent saves, so differences in their standings incorporate league-wide changes.

For the field-only trial, reproduce the released retention checkpoint and use the adjacent `finish_spring.py` to create its genuine Week 1. Compile this folder’s Swift driver against the same game library. The old role is an explicit argument because a returning head coach’s current title differs from his destination job.

```text
python -B ../finish_spring.py path/to/PersonnelEngine.exe original88367/2034-retention/<career-id>.career opening2035
swiftc -O -I <module-directory> main.swift <PersonnelCore.lib> -o compare-callers.exe
compare-callers.exe original88367/2034-review opening2035 3 24 24 duncan.json DC
```
