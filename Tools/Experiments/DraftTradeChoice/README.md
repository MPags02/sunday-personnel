# Drafting now or trading back

The replay uses the desktop game's normal engine commands to create a career, study and pin college players, reach the draft and fork the same saved clock. It never supplies a rival's private target, edits the save, or predicts whom a rival will take. The selection policy is the first available pinned player at the first specified position, ordered by public rank, followed by the same policy at the other position. When all preseason pins at a position are already taken, the GM uses a remaining visit to study and pin a replacement before reviewing terms. The output includes the quote, the next turn after a reload, the optional lost-pin report and all 224 actual draft selections reconciled to the tracker.

Run `replay.py` with Python 3 and the path to an ordinary packaged `PersonnelEngine.exe`. Each destination must be new. All simulator windows stay closed.

```powershell
$script = 'Tools/Experiments/DraftTradeChoice/replay.py'
python $script $game prepare tidewater --seed 33196 --positions CB OT
python $script $game clock tidewater clock-4
python $script $game follow clock-4 hold-4 --choice hold
python $script $game follow clock-4 move-7 --choice manual --distance 3 --bonus-round 4
python $script $game follow clock-4 move-17 --choice manual --distance 13 --bonus-round 3
python $script $game revisit clock-4 review-17 --distance 13 --bonus-round 3
```

With Windows runtime `ca4d936`, Tidewater could draft Gabriel Archer at four. He was still there at seven after a trade for seven and 103. At 17 he was gone to Pacific Point at 14, and Tidewater took Abel Lindsey. For Blue Ridge, use seed 33195 and positions `EDGE WR`, then request distance 2 with a fifth or distance 10 with a third. Pablo Turner was available at 15. Silver Basin took him at 20 before the 23rd pick. The released game showed the actual next turn and each lost pin. The `revisit` command follows the room’s displayed actions back to the scouts' files and returns to the same trade partner. In the released game all requested assets disappeared when rebuilding the same offer.

For an independently tested incoming bid, prepare seed 33194 with `OT CB`. Use the older [rival bid experiment](https://github.com/MPags02/sunday-personnel/commit/869d048aa6b06898423894bf26c91ba53fe4744f) as `$game` for `clock ... --incoming` and both `follow` commands (`--choice hold` and `--choice accept`). An offer can fail to appear in another career. The candidate offered 91 and 123 for Magnolia's 54. Holding took Tomas Hamilton at 54. Accepting led to Redwood drafting him at 62, eight picks after the trade. Magnolia’s next turn was its retained 86, ahead of received pick 91. The current released game only accepts user-initiated draft-pick proposals.

NFL teams make both kinds of decision. Brian Gutekunst described moving down while expecting an equivalently graded player on Green Bay's board. The Rams reported paying to move up specifically for Braden Fiske after drafting Jared Verse. [Green Bay account](https://www.packers.com/news/new-gm-gutekunst-pounced-on-a-rare-opportunity-20591870) · [Rams draft-room account](https://www.therams.com/news/3-takeaways-les-snead-sean-mcvay-press-conference-day-2-2024-nfl-draft-blake-corum-braden-fiske-kamren-kinchens)

## Review and follow the decision

`revisit` also checks the review candidate. It compares every available pin's identity, selected role, takeaway, confidence and individual skill ranges against the same scouting board, then checks the complete offer word for word. The receiver’s intention remains unknown. With no pins, the new game supplies no additional trade action.

`private-quote.ps1` exercises the packaged WPF game on a separate nonvisible Windows desktop. Supply the executable, `clock-4/decision.career`, its career UUID (the filename of the other original `.career` in that directory) and a log path. Add `-Candidate` for the fixed version. On a 760 × 545 desktop, the original game lost #17 and #81 after returning to the partner. The candidate's **Pinned prospects (5)** and **Back to offer** controls were both within the window. Opening Gabriel Archer showed the existing man-coverage question, limited evidence, 65–85 role grade, 61–83 closing speed, 66–92 coverage technique and three unscouted skills. Both received rights survived the round trip.

To see the regular season, continue a finished draft with `python $script $game season move-17 rookie-year-17`. Camp uses the normal proposed roster and depth. After the first selection, the policy fills different positions with remaining pinned prospects, unfilled jobs and then the best publicly ranked player across the board. Each draft reconciles all 224 names, rights, slots and selecting clubs with the actual tracker even when the owner moves the pick again. `rookies.json` separates production, snaps on offense/defense and special-teams work. Every manual alternative below starts from the same Tidewater clock and pinned files. The offered rights differ, so subsequent calls, camp results and injuries can differ too.

| Tidewater choice | Result over the next season |
| --- | --- |
| Take Archer at #4 | CB6 out of camp. Played 20 defensive snaps and 287 special-teams snaps, one breakup. |
| Move to #7 and #103 | Archer opened CB5 and played 179 defensive snaps. S Easton Ahmed, chosen with #103, played 168 defensive snaps. |
| Move to #17 and #81 | Pacific Point took Archer at #14. He played 1,101 defensive snaps in split safeties with three interceptions and five breakups. Tidewater took CB Abel Lindsey at #17 (247 defensive snaps, two breakups) and RB Jamal O’Brien at #81 (61 special-teams plays, zero rushes). |
