# In-game medical exits and the next depth-chart decision

Seven seasons across four ordinary Windows careers included 122 club games and 187 exits. All 84 game-only exits now survive in the medical file after reopening. The following same-unit play identified the next player in the recorded assignment in 168 cases. The others have an exit clock without a named replacement. A change of personnel can remove the injured player's job.

The same careers retained every original positive-duration medical record and follow-up across all clubs (2,289), and added 1,799 game-only reports including camp and postseason. The next-game availability, final club standings, season statistics and random state matched. The medical entry sits inside the existing optional player file. [Matched seasons and depth choices](../../../docs/playtests/medical-exits-and-returning-depth.json)

For Gulf Landing in seed 31741, TE1 Clayton Lawson left in Week 3 at Q1 12:27. Cyrus Acosta took his assignment on the next snap. The following week Lawson got 66 primary tight-end snaps when retained as TE1. When the GM promoted Acosta, he took 56 primary tight-end snaps and Lawson still appeared elsewhere in the package. The Week 3 medical entry was identical after both decisions.

Run each career in a separate empty directory. The four seed, offer, and year combinations were 31741/0/1, 41877/1/2, 73916/2/2 and 91327/0/2.

```text
python career.py PREVIOUS_ENGINE.exe OLD_SAVE 31741 --offer 0 --years 1 > before.json
python career.py NEW_ENGINE.exe NEW_SAVE 31741 --offer 0 --years 1 --filed > after.json
python compare.py before.json after.json OLD_SAVE/ID.career NEW_SAVE/ID.career
python depth_choice.py NEW_ENGINE.exe
```

The checks use naturally occurring game events and recorded assignments. “Exit play” uses the filmed snap clock. A game-only report records no future weeks out. Contract durability continues to use absences extending beyond the injury game. The NFL's surveillance definition likewise includes a removal from participation or a later day of missed participation. [NFL injury surveillance definition](https://www.nfl.com/playerhealthandsafety/resources/press-releases/2017-injury-data-results-media-conference-call)
