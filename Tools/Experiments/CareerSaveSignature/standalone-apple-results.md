# Apple save-signature results (#443)

The [Apple Silicon job](https://github.com/MPags02/sunday-personnel/actions/runs/47688504408/job/146205424801) ran five alternating cold-open and next-week autosave pairs at each checkpoint on both save versions. Within each version, both executables opened the same primary, produced equal complete reopened careers, and backed up the original file byte for byte. Both signed readers recovered from a same-size primary corruption with the previous modification date restored.

Each cell is the median of the paired differences between the signature and original reader. Open and save times exclude the intervening simulation. Peak memory includes advance and autosave.

| Save version | Season | Open | Memory retained at open | Peak through save | Autosave |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 | 2 | -0.053 s | +0.05 MiB | +0.06 MiB | -0.033 s |
| 2 | 15 | -0.138 s | +0.06 MiB | -8.86 MiB | -0.035 s |
| 2 | 30 | +0.709 s | +0.09 MiB | -5.97 MiB | +0.602 s |
| 3 | 2 | -0.052 s | +0.06 MiB | +0.14 MiB | +0.015 s |
| 3 | 15 | +0.818 s | +0.33 MiB | -40.22 MiB | +0.134 s |
| 3 | 30 | -0.399 s | +0.09 MiB | -78.11 MiB | -0.412 s |

On version 3 at season 30, median peak through save moved from 876.91 to 798.80 MiB. The version-3 pairs also show slower opens at season 15. Retained memory at open moved by less than 0.4 MiB throughout. These are process measurements on the hosted Mac, with one checkpoint per age.

Keep the version-2 change outside the queue. For version 3, use the [measured candidate](https://github.com/MPags02/sunday-personnel/commit/c103d90b2c6f1589fe992e21164462329a2fd713) if the confirmed-import path ships first, or the [vault-only review](https://github.com/MPags02/sunday-personnel/commit/2727a2d61208e8714554558e8747011d332c2de3) if the original import path ships. The paired measurement exercised ordinary resume and save on the confirmed-import source. The separately tested vault-only review makes the same signature change in that path. [Vault-only recovery tests](https://github.com/MPags02/sunday-personnel/actions/runs/47688972416/job/146206856551)

Queue the version-3 change after the actual #442 vault release establishes which import path is on main.
