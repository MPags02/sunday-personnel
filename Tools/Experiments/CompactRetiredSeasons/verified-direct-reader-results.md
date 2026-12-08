# Direct selected retired-player history reads

Both compact readers use the same single-pass encoded section. Every typed season matched V8 before timing.

| Career age | Players in archive | Seasons in archive | Selected players | Selected seasons | V8 section bytes | Indexed section bytes |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 64 | 64 | 32 | 32 | 30,018 | 13,973 |
| 30 | 5,870 | 44,732 | 32 | 244 | 14,184,580 | 6,342,595 |

| Career age | Reader | Median time for selected reads | Paired change against V8 | Paired change against compact reconstruction |
| ---: | --- | ---: | ---: | ---: |
| 1 | V8 reader | 2.76 ms | +0.00 ms | -2.86 ms |
| 1 | Reconstructed compact reader | 5.66 ms | +2.86 ms | +0.00 ms |
| 1 | Direct compact reader | 3.04 ms | +0.29 ms | -2.21 ms |
| 30 | V8 reader | 21.42 ms | +0.00 ms | -15.34 ms |
| 30 | Reconstructed compact reader | 36.85 ms | +15.34 ms | +0.00 ms |
| 30 | Direct compact reader | 23.80 ms | +2.43 ms | -13.01 ms |

Each checkpoint used two fresh processes. Each process ran every ordering of the three readers on the same player IDs.

## Verification and release decision

The five-file artifact matched SHA-256 `b48161223a4ebb2f950ff7b891e4a3c6b295ef15119b6482f5ad6c398ec3d436`. Its reducer reproduced the hosted summary byte for byte. The native observer compared every retired season through all three readers and reconciled reconstructed rows, file metadata and truncated slices. Both processes at each age used the same source and indexed-section hashes. The earlier single-pass study used different whole-save hashes. Its player counts, row counts, saved sizes and retired-section byte counts match this run. [Hosted Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/48066434614/job/147477559801) · [Earlier single-pass study](https://github.com/MPags02/sunday-personnel/blob/cb1b8520c43e7b09844ca6bc45258806603393dc/Tools/Experiments/CompactRetiredSeasons/native-single-pass-results.md)

At age 30 the direct reader beat compact reconstruction in all 12 matched orders and added 2.43 ms to the V8 reader's 32-player workload at the paired median. The indexed retired section was 7,841,985 bytes smaller, a 55.29% reduction. Opening that section had medians of 128.66 ms for V8 and 46.98 ms for the compact index. Encoding the complete new index still took 3.227 seconds at the median, with another 25.13 ms for compression. These are isolated archive operations measured in two processes on one age-30 save.

Keep the codec outside the Mac release queue. The direct reader addresses the lookup cost relative to compact reconstruction. Production adoption still depends on bounded conversion, whole-career recovery and Apple save measurements after the V9 and V10 release prerequisites.

- Age-1 source SHA-256 `2f39d388a135df4164d7d24fa4e06dc6fe4b2bb975c2711fed4373ebec5d9e01`
- Age-30 source SHA-256 `6e0f36318352e55387217e1261c8bf3c480724eb639427efbfc522afcb09062c`
- Age-1 indexed payload SHA-256 `e4308491171bb6338cda7f0315a89af6b89c7f63490d1c80efdb98b97c1c7956`
- Age-30 indexed payload SHA-256 `bc96d287d8548a61d64481cc43a472136ff39549e548d0018d224de369e92508`
