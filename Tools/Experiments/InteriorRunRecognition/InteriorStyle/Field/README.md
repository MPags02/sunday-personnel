# Shoot or stay square against the backside guard

Generate the original careers and the [two-opponent matchup input](../../Alternatives/README.md). Compile this directory's `main.swift` against [the separate experimental style source](https://github.com/MPags02/sunday-personnel/commit/78f0880cee7f390da716f59520ba66373682eacd). Run `field.exe matchups.json 384 matched-games.json first-divergences.json`. The observer keeps the same 52 teammates, both local coordinators, opponent, seeds and every individual skill. Only DT Colby Salazar’s preference for attacking a shoulder is changed, 0.95 versus 0.05. The player retains his depth-chart slot.

On 331 eligible Cascade Ridge handoffs, the runner cut back 81 times against the high-attack tendency and 96 against the low-attack tendency. Against North Sound the comparable results were 85 and 80 in 224 opportunities. Each arm played 384 games against each opponent. These are the subset of normal wide-zone presses that produced a backside decision for this specific tackle. Both sample totals and the game logs count his actual work only.

Two contrasting plays had the same opponent, guard and runner. Each is the first difference in the underlying football after checking earlier events, including possession, units and field position. The observer ignores only the new description of the backside technique when matching the previous film.

| Seed and situation | When Salazar shot the gap | When he stayed square |
|---|---|---|
| 982782, fourth quarter, 1:13, second-and-6 | Amir Coleman sealed him. Chase Powell cut back for 3 to Tristan Kaur. | Salazar held leverage. Powell stayed inside for 2 to Ezra Baker. |
| 982482, third quarter, 12:51, first-and-10 | Salazar beat Coleman's reach. Powell stayed inside for 4 to Jeremy Beasley. | Coleman won leverage. Powell cut back for 5 to Beasley. |

In the normal Windows market Adrian Fields had held square ten times in twelve recorded backside blocks before free agency. Columbia signed him and reopened his card at DT3 with the same previous-club evidence. A separate old-save Salazar signing generated seven genuine opportunities in a full season. His card remained ungraded for this tendency.

### Replay the two Windows decisions

Build the Windows game from [the final source](https://github.com/MPags02/sunday-personnel/commit/c5e13776e9f5f507b5a492f477f958b738cb40bf). Run these commands from this directory, supplying a new output directory for each signing.

```text
python windows.py PATH/PersonnelEngine.exe fields-save
python windows.py PATH/PersonnelEngine.exe salazar-save --retention PATH/98242-RETENTION.career
```

The first command creates a new league, takes Columbia's job, plays through 2026 and opens the following market. It saves the free-agency screen's career before offering Fields a two-year contract, then closes and reopens his signed roster file. The second starts from the original seed 98242 retention career produced by [the four-option offseason observer](../../../../replay_interior_run_scouting.py) on e3d1bcd. Use the UUID-named career at the top of that observer's output directory. The replay signs Salazar, moves him to DT2, advances every week and checks both the actual guards and his pro file on reload. [Saved decisions](saved-examples.json)

At 760 × 545 on the private Windows desktop, the signed Fields note initially ended at screen coordinate 948 while the selected report ended at 775. In the revised free-agent and signed-player reports it occupies 723–760 as the second row. Neither requires scrolling. To check the saved free agent and roster file, run each of these commands on Windows from this directory.

```powershell
.\compact.ps1 -Executable PATH/SundayPersonnel.exe -FieldsDirectory fields-save -Room market -Log market.log
.\compact.ps1 -Executable PATH/SundayPersonnel.exe -FieldsDirectory fields-save -Room roster -Log roster.log
```
