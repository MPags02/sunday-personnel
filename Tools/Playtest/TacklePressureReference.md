# Tackle pressure expectations

These studies compare the staff's expected first pressures with the actual first pressures credited to each offensive tackle. The staff uses the saved reference in the player card, camp, contract negotiations and weekly preparation.

```sh
python Tools/Playtest/run_protection_calendar.py --study tackle-reference --source PATH_TO_PUBLIC_GAME --calendar-index 0
python Tools/Playtest/run_protection_calendar.py --study tackle-years --source PATH_TO_PUBLIC_GAME
```

The fixed calendar uses the exact 272 kickoff rosters, coaches and fixtures in the protection replay. Repeat with calendar indices 1 and 2 for 816 games. For each individual play, the observer passes the event through the real gamebook, reads each actual tackle's comparable-set count and separates the first threat from later arrivals. The source for the measurements below was `0c44d4a`. Rates are reported per tackle assignment and include overtime.

| Public game, 816 matchups | Tackle sets | Actual first pressures | Staff expected |
| --- | ---: | ---: | ---: |
| Ordinary passes, underneath first read | 42,680 | 2,348 (5.50%) | 4,493.44 (10.53%) |
| Ordinary passes, deep first read | 11,855 | 2,668 (22.51%) | 3,092.44 (26.09%) |
| Screens | 8,199 | 929 (11.33%) | 953.50 (11.63%) |

On underneath reads without an extra blocker, the four-rusher zone front produced a first edge pressure on 1,368 of 21,409 tackle sets (6.39%) against 10.0% expected. Five-player man pressure produced 642 in 10,686 (6.01%) against 15.0% expected. Deep throws with four rushers and solo protection were much closer, 1,234 in 4,440 (27.79%) against 28.0% expected. First rush, protection and release decisions interact. Release time and whether a chip landed are retrospective descriptions of a play.

The career study starts six separate leagues, accepts the first job in each and advances the actual weekly game through the full regular season. The observer uses every club’s saved first-pressure reference. Across 1,632 games there were 14,542 first pressures on 125,391 tackle sets (11.60%) against 17,711.59 expected (14.13%). Of the 314 tackle seasons with at least 250 sets, 244 beat the reference. The default seeds are 28113, 59217, 85969, 127303, 140325 and 159091. Add `--career-seeds` to choose others.

Individual fortunes still differ. In seed 28113, Gabriel Avery allowed 28 first pressures on 372 sets against 62.51 expected. David Cross allowed 93 on 363 against 58.94. These two lines help check that any change preserves genuine differences in performance. The [reported issue](https://github.com/MPags02/sunday-personnel/issues/62) also includes the original Windows player-card and contract evidence.
