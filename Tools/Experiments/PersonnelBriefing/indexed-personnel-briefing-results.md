# Personnel briefing annotations on Apple Silicon

Full briefing timing matches the existing iPhone caller. Latest-16 timing compares the current caller's
full render and suffix with the explicit limit API available to a later caller.

| Fixture | Scope | Lines | Baseline median | Review median | Paired median review change |
| --- | --- | ---: | ---: | ---: | ---: |
| week1-918 | Full briefing | 100 | 2.092 ms | 0.986 ms | -1.065 ms |
| week1-918 | Latest 16 | 16 | 2.135 ms | 0.601 ms | -1.563 ms |
| review-731 | Full briefing | 100 | 2.398 ms | 1.082 ms | -1.344 ms |
| review-731 | Latest 16 | 16 | 2.362 ms | 0.521 ms | -1.855 ms |

## Release evidence

All eight process pairs matched the full rendered string array. The timed latest-16 result on the review also matched that full array's suffix. Both fixtures exposed 100 briefing lines. The full render is the path used by the existing app. The limit timing measures the optional bounded call. These timings cover the engine formatter on Apple Silicon.

The [native timing job](https://github.com/MPags02/sunday-personnel/actions/runs/48024851450/job/147341540395) used [published main](https://github.com/MPags02/sunday-personnel/commit/26b041c2f26ea7e7faf2d0eb7f3713ee159b0535) and [the engine review](https://github.com/MPags02/sunday-personnel/commit/d59d33896ae1861867b319f8223aba185ed28265). The reducer reproduced the result from the 16 compact sample files. The [released and redesigned Linux jobs](https://github.com/MPags02/sunday-personnel/actions/runs/48024851450) passed 19 focused cases each, including filed transaction output, waivers and both original pressure references.

- Artifact 16151903850, 6,045 bytes, SHA-256 `1e029ef04a4c07b11f696e563a5a4be56cef102e5c12ddee32258aec504f45b0`.
- week1-918 decompressed fixture SHA-256 `40333c6e92322025858939da3c9ea8f451315386c1624250c1aac520402d37b3`.
- review-731 decompressed fixture SHA-256 `bdb1010cd7b048747088a65b5cdcdae4dc0298a0d3742d6e06a8d9b3a837edae`.
