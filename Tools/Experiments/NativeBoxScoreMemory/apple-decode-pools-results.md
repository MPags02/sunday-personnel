# Packed-career decode pools on Apple Silicon

[Hosted result](https://github.com/MPags02/sunday-personnel/actions/runs/48006984330) compared the published V8 engine `26b041c2` with `c11a2c24`. Six pairs per career age opened the same bytes in separate processes. Trial order alternated within each age. The stored report artifact had SHA-256 `b58be268e56e4bfb35bb192b1e32c7995932adbcf505bd26b553bd91051ed675`.

| Career age | Measurement | Published median | Candidate median | Paired median change | Paired range |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 | Open | 0.722 s | 0.712 s | -0.002 s | -0.033 to +0.036 s |
| 2 | Retained memory after open | 65.533 MiB | 65.431 MiB | -0.156 MiB | -0.391 to +0.250 MiB |
| 2 | Peak memory at open | 65.533 MiB | 65.431 MiB | -0.156 MiB | -0.391 to +0.250 MiB |
| 2 | Archived book read | 0.018 s | 0.019 s | +0.000 s | -0.011 to +0.003 s |
| 30 | Open | 2.479 s | 2.416 s | -0.022 s | -0.332 to +0.370 s |
| 30 | Retained memory after open | 427.088 MiB | 427.127 MiB | -0.039 MiB | -0.203 to +0.187 MiB |
| 30 | Peak memory at open | 427.088 MiB | 427.127 MiB | -0.039 MiB | -0.203 to +0.187 MiB |
| 30 | Archived book read | 0.022 s | 0.019 s | -0.001 s | -0.015 to +0.020 s |

Both arms produced equal complete next-week careers and byte-identical backups at each age. The 30-season fixture opened from the intact primary and recovered the full career from the backup after independent vault and retired-history damage.

The 30-season paired median moved by 22 ms for open and 0.039 MiB for peak memory. Keep the decode-pool patch out of the release queue.

- Two-season fixture SHA-256 `a0dc74db263dfb0dd38c88b761964c87ecd65c41a3ff88554e10b4e8dff2fd88`
- 30-season fixture SHA-256 `1435a19613e25e2466130ff6b6a54134b8a60ae91e9e4a36d736f9e48b0aeead`
