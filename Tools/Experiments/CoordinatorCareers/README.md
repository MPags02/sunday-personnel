# A coordinator's first week at a new club

Two independent careers promoted an offseason replacement for the reputation of a club he had only just joined. Both incoming coaches had zero recorded games. [Issue and original career history](https://github.com/MPags02/sunday-personnel/issues/158)

The Windows runner takes the first GM job, finishes a season, opens retention, restarts the game and reads the recorded appointments. With `--follow` it plays six ordinary free-agent rounds, drafts the top prospect, accepts the camp roster and plays through the next season. `--opening` accepts a private copy of an existing pre-retention save. The source save stays intact.

```text
python -B Tools/Experiments/CoordinatorCareers/replay_rival_hiring.py --engine PersonnelEngine.exe --seed 73153 --club 8 --club 24 --follow
```

| Completed 2026 season | Released spring | Trial spring |
| --- | --- | --- |
| Bayou Port went 12–5, Blue Ridge 4–13 | Bayou hired Carlos Mason to replace Maxwell Jordan. Blue Ridge immediately took Mason. | Mason stayed and called Bayou’s spread offense. Blue Ridge hired Flint Hills OC Nelson Ward, who had worked all 17 games. Its staff payroll was $10.193M of $14.477M. |
| Mill Creek went 15–2, Tidewater 3–14 | Mill Creek replaced Jordan Barker with Keane Robinson. Tidewater immediately took Robinson. | Robinson stayed at Mill Creek. Returning head coach Anthony Blake kept calling its spread offense. Tidewater hired Bayou OC Harold Ahmed, who had worked all 17 games, within its $14.951M budget. |

Seed 73153 starts on released revision `50ee53d`. The 84217 comparison starts from an older completed season reproduced by the Windows build associated with the player-card season and career totals release. Open its original 2026 review with `--opening`, or use its original binary as `--source-engine` to generate that review before opening it in either comparison engine. The newer engine generates a different 84217 season from scratch. Seed 43319 on `50ee53d` had seven valid appointments and identical reports on both engines.

The saved reports include the next 17 games. In the 73153 trial Blue Ridge's returning QB Gregory Lee passed for 2,935 yards under Ward; the released branch recorded 4,137 under returning OC James Turner. Tidewater improved in its trial season, while Mill Creek's record declined. Later personnel decisions, opponents and game draws changed as the careers diverged. These are outcomes of an ordinary branching career, not isolated estimates of coaching value.
