# Opening the Retired players table on Apple Silicon

Every paired process reopened the same career and matched every displayed row against the prior full-season reader.
Half of the pairs ran the full-season reader first. Half ran the table-field reader first.

| Completed seasons | Retired players | Saved rolls | Full-season median | Table-field median | Paired change | Faster pairs |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 72 | 1 | 6.80 ms | 1.86 ms | -5.06 ms | 4/4 |
| 30 | 7,717 | 30 | 4143.86 ms | 994.75 ms | -3114.30 ms | 4/4 |

The two readers produced equal rows for all 7,717 retired players at season 30. The
table-field reader was faster in every pair at both ages. The comparison uses the
already improved honor-roll reader as its control. It measures the Retired Players
table reconstruction, with cold career open and general app memory outside the sample.
The complete player-file decode and archive bytes are unchanged by this reader.

The [Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/48136264422/job/147735017210)
generated and reopened both saved careers. Its paired output is artifact 16260695835
with ZIP SHA-256 `81821ed299d7cb96cc79316fc6b69663163031e41b6ac0e845bd98df80c879c8`.
The reducer reproduced the hosted summary byte for byte. The [focused core job](https://github.com/MPags02/sunday-personnel/actions/runs/48136264422/job/147725478963)
also passed all 26 cases, including the frozen career, the filed-versus-full comparisons
and its pressure references.

The [current release review](https://github.com/MPags02/sunday-personnel/commit/034012226c625016798801607e993e38d8ecf131)
depends on the existing queued archive and League Wire row, which supplies the measured
roll reader and shared generic archive decoder.
