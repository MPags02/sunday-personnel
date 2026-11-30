# Forced fumbles and rushing recoveries

This experiment records who forced a fumble, who recovered it, and which team starts the next play. A runner who drops the ball without contact can recover it himself, have a teammate recover it, or lose it. The underlying play remains a rush, catch, scramble or sack.

## Repeat a season

With Python 3 and a Swift development toolchain, run this from the repository root. On Windows use Developer PowerShell for Visual Studio with the Swift SDK on the path.

```sh
python Tools/Experiments/replay_fumbles.py season-64513 --seed 64513
```

The command starts a temporary game, captures the two actual lineups and the random seed for every game, and compares both scores with the career's ordinary advance-week action. It writes 18 weekly fixture files plus two JSON reports. To test another version against identical inputs, pass `--fixtures season-64513/fixtures --calendar 64513` and a new output folder.

## Six matched regular seasons

Four opening calendars and two later-career calendars provided 1,632 games on each engine. The replays use the same weekly lineups and seeds. A changed possession can alter the subsequent game.

| Play | Previous forced fumbles with a tackle or assist for the forcer | Trial |
| --- | ---: | ---: |
| Completion | 0 of 611 | 615 of 615 |
| Scramble | 0 of 46 | 41 of 41 |
| Sack | 971 of 971 | 949 of 949 |
| Designed run | Earlier gamebooks only charted the lost rushing fumble | 513 of 513 |

A further 32 designed-run fumbles had no forcing defender and awarded no defensive tackle. In this sample the forcing defender was always the primary tackler. In the 2024–25 NFL reference the defender who forced the fumble received an assist on 81 of 200 qualifying designed runs and 57 of 197 catches. The trial still needs on-field interactions that let a second defender dislodge the ball. [Real tackle-role comparison](https://github.com/MPags02/sunday-personnel/commit/b1e8442) · [Scoring investigation](https://github.com/MPags02/sunday-personnel/issues/53)

| Designed-run result | Six game seasons | NFL 2024–25 ordinary carries |
| --- | ---: | ---: |
| RB fumbles / carries | 488 / 77,496 | 170 / 23,340 |
| QB fumbles / carries | 57 / 4,927 | 34 / 1,414 |
| Own recovery | 283 | 83 |
| Opponent recovery | 262 | 125 |
| Recovery side unknown | 0 | 11 |

The game sample has relatively few QB fumbles and gives the offense more recoveries. Each modeled recovery ends the play at the fumble spot. The trial does not model an aborted exchange, a live return, an end-zone recovery or a ball going through the sideline. All fumble, loss, force and recovery counts were reconciled to the individual boxes. Each same-period next play after a running fumble was checked for possession and starting yard line. [NFL reference and phase definitions](https://github.com/MPags02/sunday-personnel/commit/f49ab52) · [Loose-ball investigation](https://github.com/MPags02/sunday-personnel/issues/35)
