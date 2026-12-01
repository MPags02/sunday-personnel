# Interception return distance on game film

Felix Smith intercepted two throws against Lake City after the Fox River GM placed him first on the corner depth chart in seed 51272. In the 30–3 regular-season finale, the second-quarter 42-yard return scored. In the fourth quarter Smith caught a throw 12 yards beyond the offense's 33 and returned it 11 yards. The next Fox River series began at the opponent's 34. The receiver and passer gained zero yards on both throws.

The previous Windows box displayed “42 return” on the score and “0” for the second play. The candidate keeps the first entry and displays “11 return” on the second. It uses the existing Yards column. Where there is no yards column, the shared film result includes the return distance. Native controls cover a charted zero, an older missing value and a pick-six.

```text
python Tools/Experiments/InterceptionReturnFilm/replay.py PREVIOUS_ENGINE CANDIDATE_ENGINE EMPTY_DIRECTORY
```

Pass `--career PATH.career` to reuse the Week 18 file instead of playing the season again. The observer checks the original game data, following possession and the packaged player's snap rows, making a separate save copy for each engine. [Issue 124](https://github.com/MPags02/sunday-personnel/issues/124)
