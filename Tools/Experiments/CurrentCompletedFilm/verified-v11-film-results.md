# Completed-film filing on V11 careers

Keep the inline film writer in the V11 prospect release. On the mature matched archive, completed-film filing reduced peak memory in all four pairs and increased cold-open time in three. It also added 1.568 ms to repeat playback of the selected game. The V11 prospect-only writer has separate evidence for faster opens and lower peak memory. [Combined film benchmark](https://github.com/MPags02/sunday-personnel/actions/runs/48051434182/job/147432634703) [Prospect-only benchmark](https://github.com/MPags02/sunday-personnel/blob/b44a5941bbe7573eca210dc639270517e29729c1/Tools/Experiments/NativeProspectArchive/verified-complete-careers.md)

| Career age | Measure | Inline median | Filed median | Paired change | Filed improved |
| ---: | --- | ---: | ---: | ---: | ---: |
| 15 | Cold open | 1.842 s | 1.579 s | −0.196 s | 2 of 4 |
| 15 | Repeat playback | 0.004 ms | 0.410 ms | +0.405 ms | 0 of 4 |
| 15 | Peak footprint | 236.767 MiB | 232.595 MiB | −4.180 MiB | 4 of 4 |
| 15 | Save size | 33.518 MB | 33.298 MB | −0.220 MB | 4 of 4 |
| 30 | Cold open | 2.884 s | 2.892 s | +0.189 s | 1 of 4 |
| 30 | Repeat playback | 0.009 ms | 1.579 ms | +1.568 ms | 0 of 4 |
| 30 | Peak footprint | 413.166 MiB | 405.885 MiB | −7.102 MiB | 4 of 4 |
| 30 | Save size | 65.127 MB | 65.134 MB | +0.007 MB | 0 of 4 |

Each age uses one checkpoint and four alternating pairs. The initial migration took 1.876 s at age 15 and 2.145 s at age 30. A single warm save at each age changed by +0.003 s and −0.174 s, respectively. The native check matched the complete careers, selected archived game, next-week careers and original recovery bytes. [Native job](https://github.com/MPags02/sunday-personnel/actions/runs/48051434182/job/147432634703)

The uploaded artifact has SHA-256 **93c0b894dfe24deaaa41c0e4617fe2ebb0cfbe43b92b1d35209ba6640924f872**. Its 26 files contain the exact product revision, the four fixture digests, 16 cold-open observations, two migrations, four warm-save timings and the summary. The pinned reducer reproduced the summary byte for byte. The independent calculation matched all four timing pairs at each age to the same selected game. [Uploaded artifact](https://github.com/MPags02/sunday-personnel/actions/runs/48051434182/artifacts/16172761261)
