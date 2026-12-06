# Right-sized archived box-score buffers on Apple Silicon (#443, #444)

The [Apple Silicon comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47654744340/job/146098466330) opened the same 315-box saved career in seven alternating fresh-process pairs. The candidate copies only the used bytes of each small compressed box into its retained buffer. Both readers wrote byte-identical legacy box-score payloads and reopened equal careers. [All 15 focused checks](https://github.com/MPags02/sunday-personnel/actions/runs/47654744340/job/146098466163) passed, including both pressure references.

| Measure | Baseline median | Right-sized median | Median paired change |
| --- | ---: | ---: | ---: |
| Post-open physical footprint | 102.05 MiB | 97.36 MiB | −4.73 MiB |
| Peak physical footprint at open | 102.05 MiB | 97.36 MiB | −4.73 MiB |
| Cold open | 894 ms | 871 ms | −20 ms |
| Read three selected box scores | 16.93 ms | 18.39 ms | +3.17 ms |

Both footprint measures fell in all seven pairs. The resampled paired footprint interval was −4.80 to −4.53 MiB. Timings were noisier. The paired intervals were −29 to +320 ms for cold opens and −0.59 to +11.02 ms for three selected reads. One save pair took 760 and 827 ms on first write and 415 and 513 ms on the repeat. These single-run save observations warrant a longer-career check because a reopened process may need to write and read many more books.

The original boxes occupied 10,157,030 payload bytes and their compressed representation needed 5,390,033 bytes. The first implementation did not realize those savings in process memory because the compressed bytes still used the larger output allocation. The right-sized implementation addresses that retained buffer while the saved box data remains byte-identical. The next release decision needs a complete 30-season comparison including the next week's save, on the existing archive dependency. [Initial measurements](https://github.com/MPags02/sunday-personnel/blob/2f7c9a3c7b6613a5d1e8c181479127192789f41a/Tools/Experiments/NativeBoxScoreMemory/initial-packing-results.md)
