# Help on an interior pass block

The protection replay follows a center or guard who can join an existing block. The regular season contains 272 fictional fixtures. Each includes both active teams, the coaches and the game's original random seed.

```sh
python Tools/Playtest/run_protection_calendar.py --study help
python Tools/Playtest/run_protection_calendar.py --study ledger
python Tools/Playtest/run_protection_calendar.py --study help --calendar-index 1
```

Use Swift and Python 3. The runner builds a temporary executable from the checkout's PersonnelCore and expands the bundled rosters. The ledger also runs on an earlier checkout with `--source PATH`, including the public control revision `0c44d4a`. For an existing expanded calendar, pass `--fixture-directory PATH`.

## Same play, same assignments

The help study replays the quarterback's actual call with the same random draws and the adjacent lineman's help switched off. It compares the original blocker/rusher pairs, the far guard's responsibility, the first threat, the quarterback's decision time and the charged blocker. A successful block by a teammate can buy time for another rusher to arrive. The possibilities include a sack, an incomplete pass or an interception.

At revision `131a309`, 3,644 of 20,196 regulation dropbacks produced an interior help plan. All 7,438 assigned player pairs in these plays matched the original call. In 682 cases the rusher had already cleared the block, 898 helpers lost at contact and 26 arrived after the quarterback acted. The remaining 2,038 plays involved a true joint block. Every contact began while both blockers and the opponent were present.

| Eligible primary set | Sets | Staff expected first pressures | Observed without help | Observed with help |
| --- | ---: | ---: | ---: | ---: |
| Center | 1,520 | 130.26 | 163 | 132 |
| Guard | 2,124 | 181.44 | 190 | 166 |

Week 8, fixture 119, Q1 4:01, play 24 gives a close decision. Julian Reese reached Esteban Felton's set against Victor Nelson at 0.917 seconds. Malik Lam could take the other gap against Jesse Alvarez. Leo Curtis completed the pass. Replaying that snap without Reese's block produced a sack.

## From kickoff

The ledger runs every game from kickoff. Changing one result can change the subsequent down, clock or call. Regulation sacks moved from 1,064 on the public control to 1,069 with help. In the separate same-play comparison, sacks fell from 1,082 to 1,069. The whole-game staff reference and individual set counts in the ledger include overtime. One calendar is enough to check the assignment identities; it offers a limited estimate of a long-term league rate.

Repeating the 272 matchups with alternate seeds at calendar indices 1 and 2 produced 6,166 joint blocks across all 816 games. All 22,520 original assignments matched. The first defender had already cleared his blocker in 2,072 rejected attempts. With the quarterback's call and draws held fixed, pressure fell from 13,320 to 13,206 on 60,316 dropbacks and sacks from 3,304 to 3,264. Replaying from kickoff yielded 3,288 and 3,264 sacks over the same 816 matchups. On the 4,583 eligible center sets, 391 first pressures with help compared with 395.18 expected by staff. On the 6,440 eligible guard sets the figures were 532 and 544.85.

For the NFL tracking comparison, including repeated-frame proximity and its limitations, see the [paired-blocker study](https://github.com/MPags02/sunday-personnel/tree/playtest/measure-shared-interior-protection). The [design and prior trials](https://github.com/MPags02/sunday-personnel/issues/50) include the adverse effects of adding more individually graded rushes.
