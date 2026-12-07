# Season vault compression boundary

The released writer applies raw LZ4 to a single archive page through 128 MiB (134,217,728 bytes). Larger pages are written raw. On the previously measured seed-64511 V8 career the expanded vault was 24.94 MB at season 10, 50.43 MB at season 20 and 76.05 MB at season 30. The saved season-30 vault occupied 41.70 MB. Continuing the measured decade-scale growth would cross the limit around season 53 in that career.

[Current archive codec](https://github.com/MPags02/sunday-personnel/blob/549f3b676ce03cef66d050738b987ead2813ca50/Sources/PersonnelCore/League/CareerArchivePage.swift) · [Released V8 measurements](https://github.com/MPags02/sunday-personnel/actions/runs/47828739652/job/146661729751)

The study cycles archived bytes extracted from four bundled careers to test the boundary without writing a large save. Every layout restored the same byte length and SHA-256 through the current Apple raw-LZ4 encoder and decoder. Each result includes modeled block metadata at 16 bytes per block.

| Expanded bytes | 1 MiB blocks | 4 MiB blocks | 16 MiB blocks |
| ---: | ---: | ---: | ---: |
| 76,048,691 | 39,717,890 | 39,649,147 | 39,631,739 |
| 134,217,728 | 70,195,861 | 70,074,914 | 70,045,476 |
| 134,217,729 | 70,195,878 | 70,074,931 | 70,045,493 |

One byte above the limit, the released policy stores all 134,217,729 bytes uncompressed. The 16 MiB layout used 70,045,493 bytes on this archive sample, 47.8% smaller than that raw fallback. Each block permits a raw fallback if the encoder cannot shrink it.

The test stream is a repeated archive sample, so it does not predict a particular late career's compression ratio. This experiment checks the storage boundary and the exact bytes. A release change also needs a versioned reader, bounded block validation, backup recovery, and full-file measurements of save, reopen and autosave memory.

The [recorded results](bundled-boundary-results.json) include source fixture hashes, block sizes and restored stream digests.
