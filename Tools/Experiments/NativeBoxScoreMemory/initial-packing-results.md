# Apple Silicon measurements for packed archived box scores (#443, #444)

The [Apple Silicon test](https://github.com/MPags02/sunday-personnel/actions/runs/47652633306/job/146091896901) cold-opened the same saved career in seven alternating pairs of fresh processes. Both readers loaded 315 archived box scores. The saved box payloads matched byte for byte, and both readers decoded and reopened the same career. [All 15 focused Swift checks](https://github.com/MPags02/sunday-personnel/actions/runs/47652633306/job/146091897215) passed, including both pressure reference suites.

| Measure | Baseline median | Packed median | Median paired change |
| --- | ---: | ---: | ---: |
| Process footprint after open | 102.08 MiB | 103.24 MiB | +1.16 MiB |
| Peak process footprint at open | 102.08 MiB | 103.24 MiB | +1.16 MiB |
| Cold open | 1,212 ms | 1,264 ms | +16 ms |
| Read three selected books | 23.54 ms | 23.39 ms | +1.79 ms |

Mach process footprint rose in all seven pairs even though the compressed payload lengths totaled 5,390,033 bytes, versus 10,157,030 bytes for the original box scores. Timing varied across the short sample. The interval obtained by resampling the seven paired cold-open differences was approximately −66 to +132 ms.

A focused check on the development Mac showed that setting compressed `Data.count` to the bytes used can leave the original backing allocation attached. Across three representative output buffers, a 78,000-byte visible prefix retained an allocation of 327,680 bytes in the largest example. Copying only the used bytes reduced that allocation to 81,920 bytes. This result motivates a revised experiment with physically smaller backing buffers for the individual box scores. Keep the initial candidate out of the release queue. [Original candidate](https://github.com/MPags02/sunday-personnel/commit/eb945f6f4594e14f57e366ed41b76b6b3b55a86b)
