# Bounded compact retired history on Apple Silicon

This comparison measures the retired section. The original writer re-encodes the full V8 section. The mixed writer migrates up to 128 players and 512 KiB of their original season data per rebuild, then re-encodes the legacy remainder and reuses the earlier compact pages. Each age uses two fresh processes, with V8 measured first in one and last in the other.

| Age | Rebuild | Converted so far | Remaining legacy | Mixed bytes | V8 section rebuild | New index work | Whole mixed section rebuild | Mixed section reopen |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1 | 64 | 0 | 14,107 | 0.001 s | 0.009 s | 0.009 s | 0.000 s |
| 30 | 1 | 128 | 5,742 | 14,080,897 | 0.233 s | 0.054 s | 0.202 s | 0.143 s |
| 30 | 2 | 245 | 5,625 | 13,926,674 | 0.233 s | 0.102 s | 0.315 s | 0.181 s |
| 30 | 3 | 369 | 5,501 | 13,785,537 | 0.233 s | 0.074 s | 0.201 s | 0.157 s |
| 30 | 4 | 484 | 5,386 | 13,636,144 | 0.233 s | 0.076 s | 0.195 s | 0.142 s |
| 30 | 5 | 599 | 5,271 | 13,488,490 | 0.233 s | 0.081 s | 0.204 s | 0.137 s |
| 30 | 6 | 726 | 5,144 | 13,336,474 | 0.233 s | 0.078 s | 0.189 s | 0.135 s |
| 30 | 7 | 854 | 5,016 | 13,191,713 | 0.233 s | 0.067 s | 0.184 s | 0.138 s |
| 30 | 8 | 976 | 4,894 | 13,036,919 | 0.233 s | 0.089 s | 0.220 s | 0.144 s |
| 30 | 9 | 1,095 | 4,775 | 12,889,677 | 0.233 s | 0.098 s | 0.229 s | 0.138 s |
| 30 | 10 | 1,223 | 4,647 | 12,741,642 | 0.233 s | 0.075 s | 0.202 s | 0.132 s |
| 30 | 11 | 1,335 | 4,535 | 12,593,800 | 0.233 s | 0.087 s | 0.201 s | 0.134 s |
| 30 | 12 | 1,427 | 4,443 | 12,452,473 | 0.233 s | 0.081 s | 0.199 s | 0.121 s |

At age 1, the saved V8 retired payload occupied 30,018 bytes. The mixed byte count includes its per-page metadata.
At age 30, the saved V8 retired payload occupied 14,184,580 bytes. The mixed byte count includes its per-page metadata.
Both layouts retain the complete histories.

The season-30 retired section saved 12.2% after 12 rebuilds. It still had 4,443 legacy players. The slowest paired median mixed rebuild took 0.315 s, compared with 0.233 s for V8. This isolates the retired section. The result leaves a full-career save and reopen comparison pending.

The uploaded summary reproduced byte for byte from the checksum-verified archive. Every migration stayed within both budgets and retained all earlier compact-page checksums on both measurement orders. [Hosted benchmark](https://github.com/MPags02/sunday-personnel/actions/runs/48081203745)
