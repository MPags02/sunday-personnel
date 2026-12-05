# Where linebacker awareness changes the same handoff

[The paired run](https://github.com/MPags02/sunday-personnel/actions/runs/47471968687) compared 80,095 ordinary year-six handoffs in eight careers on released b113. It copied the actual pre-run game state and random stream before each intervention. Every comparison used the same call, blockers, defensive personnel, field position and pre-snap fatigue. The unchanged game result advanced each career. The measured awareness gained since season one was restored at one decision at a time.

| Intervention | Yards per carry | Stuffed runs | Ten-yard gains | Changed lane reads |
| --- | ---: | ---: | ---: | ---: |
| Released calculation | 4.234 | 14,188 | 8,391 | 0 |
| Restore awareness in the initial lane | 4.473 | 13,019 | 9,103 | 4,218 |
| Restore awareness in the lead defender's arrival | 4.234 | 14,184 | 8,390 | 0 |
| Restore awareness in the runner's contact matchup | 4.320 | 13,815 | 8,519 | 0 |
| Restore awareness at all three decisions | 4.563 | 12,617 | 9,237 | 4,218 |

The initial lane accounted for most of the measured effect. Restoring its awareness term alone raised yards per carry by 0.239 and changed the read on 5.27% of matched handoffs. The contact stage raised yards per carry by 0.087. The lead arrival stage changed which defender stood first in 344 replays and had a negligible effect on aggregate yardage.

[The career development replay](https://github.com/MPags02/sunday-personnel/actions/runs/47470123905) found that the largest same-player awareness changes occurred during retention, with comparable gains across several offensive and defensive positions. The initial run calculation can turn that general progression into a defensive advantage before the engine measures which defender actually reaches the play. A candidate should tie the early lane to the front's blocking matchups and preserve awareness for actual recognition and contact.
