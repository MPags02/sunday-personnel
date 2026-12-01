# Opening-week game review

The observer accepts each of the three offered jobs in a separate copy of a new career. It advances one week, opens the same Office result link the desktop presents and follows its Scoring plays action. It records the game and dated archive from the resulting save. Every football result comes from ordinary Windows gameplay.

```powershell
python -X utf8 Tools/replay_opening_game.py STOCK_ENGINE.exe stock 72431 72432 72433 72434 72435 72436 72437 72438 72439 72440
python -X utf8 Tools/replay_opening_game.py CANDIDATE_ENGINE.exe candidate 72431 72432 72433 72434 72435 72436 72437 72438 72439 72440 --appointments stock --advance
python -X utf8 Tools/Experiments/OpeningGameReview/compare.py stock candidate
```

Both output directories must be new. `--appointments` reuses the stock game's original job offers and opening rosters. `--advance` copies each postgame save, advances another week, restarts the engine and compares the archived Week 1 rows. The results include positive scoring, blowout and overtime controls.

On stock 5d32665, Port Union's 21–17 win (72433, second offer) opened with Paul Tanner's first-quarter touchdown run. Its archive contained three plays. The full Week 1 tape had fourth-and-goal at Port Union's three with 54 seconds left. Isaiah Dunham threw incomplete to José Clarke with Cole Gallagher in coverage. The two Port Union plays that followed ran out the clock. In Iron Harbor's 21–27 loss (72431, third offer), the archive ended on a 30-yard fourth-down conversion. Tristan Hayward sacked Heath Wilder on the next and final snap.

The existing scoring list already distinguishes the tying touchdown from the winning extra point. Mill Creek's 27–26 win (72431, first offer) credits Oliver Wilder and Walter Benton with the tying touchdown and Ezra Freeman with the winning PAT at 0:23.

The private desktop check opens the real game at 760 × 545, filters the Office to **Last game**, uses **Open game** and reads the initially selected snap and player credits. It validates their complete rectangles inside the report viewport without scrolling. The supplied harness creates a dedicated, noninteractive Windows desktop.

```powershell
$save = (Get-ChildItem stock/72433/1 -Filter '*.career').FullName
powershell -NoProfile -ExecutionPolicy Bypass -File Tools/Experiments/OpeningGameReview/private-review.ps1 -Executable STOCK_GAME.exe -CareerFile $save -ExpectedTitle Run -ExpectedPlayer 'Paul Tanner' -Log stock-private.txt
powershell -NoProfile -ExecutionPolicy Bypass -File Tools/Experiments/OpeningGameReview/private-review.ps1 -Executable CANDIDATE_GAME.exe -CareerFile $save -ExpectedTitle 'Final chance' -ExpectedPlayer 'Cole Gallagher' -Log repaired-private.txt
```

The Green Bay–Chicago official gamebook records Green Bay's go-ahead touchdown and later credits Karl Brooks with the final 46-yard field-goal block that preserved the 20–19 result. [NFL gamebook, November 17, 2024](https://static.www.nfl.com/gamecenter/ae9d5369-1312-11ef-afd1-646009f18b2e.pdf#page=14).

## Five-season comparison

Run `python Tools/Experiments/OpeningGameReview/nfl_closing_plays.py NFL_DATA_DIRECTORY` with the five regular-season play-by-play CSVs, gzip compressed, for 2021 through 2025. The observer checks the final trailing club, the score before and after its last attempt, the fourth-quarter clock or overtime and the following recorded plays. It counts a kick only when a make could have tied or won. The cases below are mutually exclusive under those rules. A special-teams return, penalty or tying game can end another way. [nflverse play-by-play release](https://github.com/nflverse/nflverse-data/releases/tag/pbp).

| Observed NFL sample | Games |
| --- | ---: |
| Regular-season games | 1,359 |
| Finished one score apart | 723 |
| Eligible ending: lost fumble or interception | 134 |
| Eligible ending: failed fourth down | 129 |
| Eligible ending: other final run or pass | 86 |
| Eligible ending: tying or winning field goal missed or blocked | 31 |

On the repaired Windows game, all 30 matched opening scores, scoring summaries, existing highlights and final-three-minute plays were preserved. Eleven games had a qualifying closing chance. The previous game had omitted nine clips. In two others the existing clip moved to the first row without duplication. All 30 archives reopened identically after playing the following week and restarting the engine.
