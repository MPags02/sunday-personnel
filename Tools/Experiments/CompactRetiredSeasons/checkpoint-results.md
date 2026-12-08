# Indexed retired seasons on released career checkpoints

The [completed Apple Silicon study](https://github.com/MPags02/sunday-personnel/actions/runs/47919779402/job/146979353882) used released engine d4230fb2 and seed 64511. The released Swift save writer produced version 8 checkpoints at seasons 1, 15 and 30, then reopened each checkpoint and checked career equality. The observer read the released retired-history page, checked its checksum and measured an indexed version with one shared field table and separate player slices.

| Season | Full released save bytes | Retired files | Player seasons | Released section bytes | Indexed section bytes | Section reduction |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 5,059,673 | 64 | 64 | 30,018 | 13,502 | 55.0% |
| 15 | 33,246,391 | 2,861 | 16,421 | 5,401,359 | 2,251,442 | 58.3% |
| 30 | 64,218,514 | 5,870 | 44,732 | 14,184,610 | 6,050,679 | 57.3% |

The season-30 section is 8,133,931 bytes smaller in the trial. The released Swift player-history reader compared every reconstructed player with the original, including first and last season, optional name and position, individual season lines, and array order. The result includes 46,886 floating-point values at season 30.

The indexed section is an experimental encoding. The existing save reopens through the released reader, and the experiment verifies reconstructed retired histories separately. Initial migration, repeated autosave, selected-player access time, peak memory, and recovery with a versioned indexed writer still need production checks. [Checkpoint sizes and digests](checkpoint-results.json)
