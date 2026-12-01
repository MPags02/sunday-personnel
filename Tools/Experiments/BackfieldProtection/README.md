# Scouting the back who will help protect the quarterback

On public `7cd4e78`, Lake City had 29 running backs to scout and North Sound had 21. Every player offered the same two kinds of college film, zone and power carries. The GM completed both studies, an interview and a workout for four attainable prospects in each class. At the same fourth-round pick in each league, the GM drafted either of two studied players, applied the same camp decision, raised the selected player to RB1, closed and reopened the game, and played the entire regular season.

| Club and pick | Candidate | Public rank | Camp depth before promotion | Carries | Contact on protection pickups | Bought time for intended read |
| --- | --- | ---: | --- | ---: | ---: | ---: |
| Lake City #108 | Tristan Austin | 117 | RB4 | 167 | 12/15 | 1 |
| Lake City #108 | Isaac Mensah | 125 | RB4 | 187 | 7/8 | 0 |
| North Sound #102 | Christian Phillips | 104 | RB3 | 178 | 27/38 | 3 |
| North Sound #102 | Anthony Maxwell | 161 | RB3 | 152 | 14/24 | 0 |

The named plays reconcile to the individual season totals in all four 17-game calendars. A contacted rusher can still beat his block. A passer can also get the ball away despite a missed pickup. In Week 13, play 48, Austin picked up Rashad Barnes on the edge, buying Dante Fields time to throw an incompletion. In Week 2, play 70, Austin missed Damian Spencer and Fields completed the pass. Austin’s default pre-draft takeaway described running through contact. Immediately after signing, his pro staff identified pass protection as one of his jobs. That skill was unavailable as a college scouting assignment.

PFF charted 48 pass-blocking snaps by Jonathon Brooks in its 2024 draft class and 130 for LeQuint Allen in the 2025 class. Those are possible exposures, with actual rush assignments varying inside them. Minnesota describes rookie Jhurell Pressley learning the job after a college offense that ran close to three quarters of its plays. Green Bay describes how Emanuel Wilson had to learn whom to pick up and how to handle late changes before coaches trusted him. [PFF, 2024 college chart](https://www.pff.com/news/draft-2024-nfl-draft-class-best-at-everything-running-backs) · [PFF, 2025 college chart](https://www.pff.com/news/draft-2025-nfl-draft-highest-graded-running-backs-every-key-category) · [Minnesota](https://www.vikings.com/news/pressley-picking-up-pass-protection-as-rookie-rb-17436023) · [Green Bay](https://www.packers.com/news/packers-rb-emanuel-wilson-ready-to-go-if-needed-in-place-of-josh-jacobs-nov-19-2025)

### Replay

Run from this folder with a separately copied Windows engine. The frozen Windows executable's SHA-256 is `728284CA194A10A8503D626C8FF34D010AD511F4C0E2F1997D9F3089DBF206EA`. Each new league and its fork folders must initially be empty. These commands use normal GM and calendar actions. The observer reads the gamebook after each completed week, records the assigned rusher, and independently verifies all 17 gamebooks against the member club's season line.

```powershell
foreach ($seed in @(98409,98437)) {
    python choices.py $engine "$study/class-$seed" --seed $seed
    python choices.py $engine "$study/class-$seed" --choice 0
    python choices.py $engine "$study/class-$seed" --choice 1
}
```

### Following the protection study into the pros

Repeat the same commands in fresh directories with the protection candidate, adding `--protection` to the first command for each seed. Between the original and candidate leagues, the four prospect identities, ranks, draft position, team, rookie workloads and individual pickup results agree. The candidate additionally files the original protection projection and shows the player’s actual professional sample alongside it. A successful contact means the back got between the assigned rusher and his quarterback. The intended route may still be covered, the contact may come too late, or the quarterback may get the throw away without help.

| Prospect | College contacts / assignments | Scout’s read | Rookie contacts / assignments |
| --- | ---: | --- | ---: |
| Tristan Austin | 22/26 | Can he pick up the rush consistently? | 12/15 |
| Isaac Mensah | 39/61 | Can miss the rusher in protection. | 7/8 |
| Christian Phillips | 3/4 | Few pass-protection pickups on film. | 27/38 |
| Anthony Maxwell | 13/15 | Can he pick up the rush consistently? | 14/24 |

We also studied every back in 24 new classes, 480 prospects in total. Each faced the same six professional edge rushers in 160 matched passing plays per opponent, with the same quarterback, tackle and receiver. These deliberately assigned rushes test the back’s projected job. They do not estimate how often his future coach will ask him to stay in. The 45 positive projections contacted 75.0% of those rushers. The 88 concerns contacted 51.6%, the 231 mixed projections 63.0% and the 114 small samples 60.2%. Two backs had zero assigned college rushers. They received no directional read. A simple calibration trained on the other 23 classes reduced mean absolute error in the held-out class from 4.654 to 4.151 percentage points overall, improving 20 of the 24 classes. Pro totals, including bought releases and team sacks, are in `results/transfer.json`.

To reproduce the transfer test on Windows with the candidate's optimized Swift test build, point `$products` to `.build/out/Products/Release-windows-x86_64` and use the matching Swift runtime on PATH.

```powershell
swiftc -O -I "$products" -L "$products" -lPersonnelCore matchups.swift -o "$study/matchups.exe"
& "$study/matchups.exe" "$study/assigned-rushes.json"
python compare_tape.py "$study/assigned-rushes.json" "$study/transfer.json"
```

The compatibility observer opens two copies of the same pre-feature board, compares each old rating and role, attempts the newly listed protection study, and reopens the prior season's finished player file. The two boards supplied 165 and 171 available prospects. Stored old tape and dated player reports remain readable. An uncharted college season has no generated pickup result.

```powershell
foreach ($seed in @(98409,98437)) {
    python legacy.py $originalEngine $candidateEngine "$study/class-$seed" "$study/legacy-$seed"
}
```

For the native Windows card check use `private-card.ps1 -Executable $desktop -CareerFile $fourthRoundSave -CareerID $id -Log $result` on the candidate Lake City save. The observer verifies its private Windows desktop before launching the game. At 760 × 545 both players' scouting takeaway, draft action and individual ratings button fit without scrolling. It opens each ratings view, returns to the same prospect and closes the copied career.
