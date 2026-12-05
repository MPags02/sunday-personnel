# Long-career week, market and draft latency

Seed 64511 ran ten seasons on public `1bea4331` and [review `f24035b4`](https://github.com/MPags02/sunday-personnel/commit/f24035b427c6a03db8b1143648dbf73222382e62). The GM advanced ordinary weeks, resolved six free-agency rounds per spring, took the highest available public-board player at each of his picks, and completed cutdown before the next year. The measurements exclude autosaves. The two arms ran on separate hosted Linux runners. The initial one-season repeat on public source measured 0.058 seconds per pick, compared with 0.052 seconds on the ten-season public run. [One-season repeat](https://github.com/MPags02/sunday-personnel/actions/runs/47527505969)

| Season | Free agents at draft | Mean regular-season week | Six bidding rounds | Mean GM pick | Offseason |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 16 | 0.36 s → 0.27 s | 1.87 s → 1.32 s | 0.05 s → 0.03 s | 5.10 s → 3.64 s |
| 5 | 646 | 0.49 s → 0.31 s | 10.23 s → 7.41 s | 1.25 s → 0.48 s | 24.43 s → 13.75 s |
| 10 | 923 | 0.75 s → 0.44 s | 17.25 s → 11.66 s | 2.61 s → 1.03 s | 43.91 s → 23.22 s |

Both arms produced the same complete final career bytes. The SHA-256 was `bc61d93847638d8cb5b6ff33d72dbfcf2124311c2f53d5949ff00ca5fbe6bc93`. The timings reflect one deterministic career and hosted Linux measurements. They do not measure iPhone hardware or include disk saves. [Public baseline](https://github.com/MPags02/sunday-personnel/actions/runs/47528144679) · [Review replay](https://github.com/MPags02/sunday-personnel/actions/runs/47528144708)

The patch reuses the evidence behind the staff's overall and skill reads, reuses the agent's quote within a negotiation, and keeps each club's affordable veteran alternatives while that club's roster is unchanged on the draft clock. Draft latency still grows as the pool expands. [Machine-readable comparison](results.json)
