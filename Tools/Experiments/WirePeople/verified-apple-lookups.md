# League Wire player lookup on Apple Silicon

The probe compiled the exact old and new Wire and Almanac reader methods from the Swift source with the selected roster code. Both methods read the same synthetic career in alternating order. Every measured call matched the old names, positions, club assignments and scouting chips. Separate assertions covered last-record precedence for duplicate retired records, an archived name and position stored on different seasons, and an unknown player ID.

The hosted Apple timing job was cancelled before taking a runner. The same [probe and fixture](https://github.com/MPags02/sunday-personnel/tree/c600e390458189140a6c91fb704d77391d07a45c/Tools/Experiments/WirePeople) ran locally on Apple Silicon with Swift optimization enabled and deterministic hashing. The table uses the lower median of 40 calls per arm and measures the people lookup only.

| Retired records | Request | Prior lookup | Selected lookup |
| --- | --- | ---: | ---: |
| 72 | Active players | 0.212417 ms | 0.031791 ms |
| 72 | Active and historical players | 0.266916 ms | 0.074166 ms |
| 7,717 | Active players | 0.506375 ms | 0.031417 ms |
| 7,717 | Active and historical players | 0.529083 ms | 0.137917 ms |

The [core release gate](https://github.com/MPags02/sunday-personnel/actions/runs/48370246594/job/148540221577) passed the roster and archive checks with the unchanged pressure references. The [native iPhone walkthrough](https://github.com/MPags02/sunday-personnel/actions/runs/48370246594) still governs release placement.
