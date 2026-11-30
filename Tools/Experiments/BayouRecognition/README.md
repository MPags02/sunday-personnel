# Which pressure did the quarterback react to?

The original game and the observation-only peer resolver use the same call, passer, eligible receivers, protection assignments, opposing rush, coverage and random draw. We check every scored pass against the official gamebook and verify the peer produced the original result and yards. Nullified plays are excluded. This study adds no runtime code or new GM controls.

| Pressure disrupted Bishop before the original throwing motion | Sacks when recognized | Sacks when first threat went unrecognized |
| --- | ---: | ---: |
| His 17 actual 2028 games | 6/70 (8.6%) | 95/113 (84.1%) |
| 119 more games against those opponents | 63/604 (10.4%) | 571/712 (80.2%) |
| Opponents in the actual 17 games | 1/49 (2.0%) | 27/35 (77.1%) |
| Opponents in the additional 119 games | 14/387 (3.6%) | 187/283 (66.1%) |

Another 24 of Bishop’s original 207 pressures arrived while his original passing motion could finish. All 101 sacks began with a defender assigned to a blocker. The rush still could win the block. The quarterback’s initial recognition depended on awareness, patience, time to pressure and defensive disguise. The assigned lane was open to a full QB escape on 82 of the unrecognized-pressure snaps, but 65 still finished in sacks. A successful climb to pass, a failed escape and any legally available fast throw pose different decisions.

On 12 of the sacks Bishop’s first read was vertical and the assigned complementary short receiver had enough time to make his break and release even at the slowest timing allowed for the called short route. At 13:01 in the first quarter of Week 1, Taylor Andrade’s vertical window was still developing after Isaiah Hale reached Bishop. The assigned short receiver was Walter Logan, covered by Hassan Gilbert. His route’s timing made a throw physically possible. The current model cannot establish whether Logan had separated at that moment because the QB never saw him. A hot read is a protection answer against extra pressure, and zero of these 101 sacks had an unassigned extra rusher arriving first. Any proposed alternative should test the actual block, receiver, defender and pressure timing. [Mike Tomlin on primary receivers, progressions and hot reads](https://www.steelers.com/news/tomlin-on-mitch-mason-green-dot-guys) · [All counted decisions and named plays](../../../docs/playtests/bayou-recognition.json) · [Related issue](https://github.com/MPags02/sunday-personnel/issues/2)

Use the baseline PersonnelCore library from 7cb66e1, compiled with testing enabled, and the 17 public Bayou fixtures. Generate the Swift study source with the command below. Compile and link it to that library, then run the resulting executable with fixtures.ndjson. The program writes JSON to standard output. The seven additional draws per opponent use the same offsets as the previous public study. [Weekly input file](https://github.com/MPags02/sunday-personnel/blob/d73669fd266ba6b8d3bdef3a7c610207f1652372/Tools/Experiments/BayouPassProtection/fixtures.ndjson)

    python generate.py /path/to/main.swift
