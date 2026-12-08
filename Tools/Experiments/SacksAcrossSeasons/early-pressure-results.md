# Quarterback pressure decisions in the first two seasons on released #474

The official sack rate fell 0.951 percentage points from season one to season two. On the exact same second-season fixtures, restoring both opening-season inputs raised sacks by 0.334 points [0.236, 0.430] in all eight careers. That recovered about 35% of the early decline. The recognition-awareness arm raised sacks by 0.271 points [0.193, 0.342] in all eight careers. The escape-speed arm raised them by 0.053 points [0.009, 0.098] in six. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47978515299)

Season one had 1.381 percentage points more charted pressure than season two. Restoring both post-threat inputs moved charted pressure by -0.034 points [-0.152, 0.088] while raising the share of those pressures that ended in sacks by 1.219 points [0.937, 1.493]. Recognition fell by 2.282 points and discards by 1.488 points. About two-thirds of the early sack-rate gap remained. Differences in how often the offense gets pressured and in other parts of converting pressure into sacks remain candidates for measurement.

This is a diagnostic on public d4230fb2. Each career's restoration uses the measured change among its own charted post-threat decisions, averaging -3.83 points of awareness and -1.33 points of speed across seeds. The observer leaves roster ratings as booked and changes only the inputs to post-threat recognition or to movement and scramble decisions. Each replay starts from the same second-season roster, roof and seed. Subsequent play sequences can diverge. The unchanged duplicate matched the complete saved second-season ledger in each career. Both original seasons matched the archived season-level ledgers. [Replay observer](https://github.com/MPags02/sunday-personnel/commit/59cedfca84d621573cb1185512b8f76899c4d329)

Each row covers eight careers and 2,176 regular-season games. Rates are averaged over careers. Official sack rate uses pass attempts plus sacks. The charted pressure columns use the replay's pressure ledger. Recognition, scrambling and discarding use only charted plays that reached the observed post-threat decision. Comparison cells are percentage-point changes with 95% intervals obtained by resampling the eight careers as pairs.

| Arm | Sack rate (%) | Charted pressure (%) | Sacks per 100 charted pressures | Recognized (%) | Scrambled (%) | Discarded (%) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Season one | 8.060 | 29.628 | 27.275 | 55.587 | 19.591 | 45.554 |
| Season two | 7.108 | 28.248 | 25.220 | 57.970 | 20.248 | 47.450 |
| Season-two recognition awareness | 7.379 | 28.126 | 26.299 | 55.734 | 20.691 | 45.736 |
| Season-two escape speed | 7.161 | 28.329 | 25.335 | 57.910 | 19.677 | 47.738 |
| Both season-two inputs | 7.442 | 28.214 | 26.439 | 55.688 | 20.158 | 45.962 |

| Comparison | Sack rate | Charted pressure | Sacks per 100 charted pressures | Recognized | Scrambled | Discarded |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Season one minus season two | +0.951 [+0.734, +1.184] | +1.381 [+0.898, +2.155] | +2.055 [+1.420, +2.673] | -2.384 [-3.172, -1.635] | -0.657 [-1.269, -0.002] | -1.896 [-2.486, -1.196] |
| Season-two recognition awareness minus season two | +0.271 [+0.193, +0.342] | -0.121 [-0.251, +0.006] | +1.079 [+0.824, +1.358] | -2.236 [-2.667, -1.811] | +0.443 [+0.195, +0.705] | -1.714 [-2.152, -1.313] |
| Season-two escape speed minus season two | +0.053 [+0.009, +0.097] | +0.081 [+0.024, +0.138] | +0.115 [-0.013, +0.242] | -0.060 [-0.238, +0.106] | -0.571 [-0.792, -0.353] | +0.288 [+0.130, +0.443] |
| Both season-two inputs minus season two | +0.334 [+0.236, +0.430] | -0.034 [-0.152, +0.088] | +1.219 [+0.937, +1.493] | -2.282 [-2.771, -1.788] | -0.090 [-0.374, +0.209] | -1.488 [-1.859, -1.156] |

Unpack the two hosted JSONL artifacts into one folder. Their archive SHA-256 values are `7fa88702b31c383750e216854e2247eb2f23cff487e6e9ba8709d8e81b07d0ba` and `c42dcff79089fb9351410aec59ad8f927729ecde916a11d2cc1ea69c39f28061`.

```sh
git show 59cedfca:Tools/Experiments/SacksAcrossSeasons/early-pressure-control.json > /tmp/early-pressure-control.json
python3 -B Tools/Experiments/SacksAcrossSeasons/early-pressure-results.py /path/to/artifacts /tmp/early-pressure-control.json
```
