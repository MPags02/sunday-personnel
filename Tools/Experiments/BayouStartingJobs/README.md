# Bayou’s choice between a quarterback and three other starters

In spring 2030, Bayou ranked Solomon Boyd first among its quarterback targets. The staff projected him at 95 and returning passer Nathan Cross at 77. Boyd’s agent would accept Bayou’s planned four-year deal. Every year fit its protected cap room. In the released game, three earlier signings consumed that room and Boyd remained unsigned through all six rounds. [Original six-round study](https://github.com/MPags02/sunday-personnel/tree/c855a607872e94cc34853157739cbf56daa51d7a/Tools/Experiments/FourthYearEmployment) · [Market issue](https://github.com/MPags02/sunday-personnel/issues/1)

## The deals the club actually made

| Bayou’s 2030 choice | Round-one commitments | Protected QB signing room after round one, current / following year |
|---|---|---:|
| Released game | CB Samuel Quinn $23.630M for one year, OT Walter Brooks $26.450M for two, OG Louis Jackson $9.650M for one | $3.788M / $54.888M |
| Reserve the original four-year QB bid | Boyd $49.550M per year, $97.118M guaranteed. Jackson $9.650M for one year. | $3.568M / $31.788M |
| Reserve the minimum acceptable fully guaranteed year | Boyd $42.950M guaranteed. OG Noel Davenport $13.369M for three years, $18.449M guaranteed. | $6.449M / $68.719M |

The original club entered with $61.268M in QB signing room. Each alternative protected Bayou’s own funded offer until the quarterback chose. Earlier signings could proceed when both contracts fit in every year. The player still received the same bid assessment, agent decision and available-cap checks as other rivals. Both offers won. Quinn chose Blue Ridge and Brooks had no signing in that round on either alternative. [Four years of cap obligations](actual-cap-commitments.json) · [Contracts, spring signings and regular-season lines](actual-starting-jobs.json.xz)

## What Bayou bought elsewhere

The released club selected QB Cameron Grant at pick 37. He completed 311 of 457 passes for 3,367 yards, 24 touchdowns and eight interceptions. Cross added 743 passing yards. Quinn played 1,005 snaps. Brooks played 849 and allowed seven charted pressures on 233 pass-block assignments. Jackson played 582.

In the four-year trial, existing tackles Louis Frost and Jared Fields played 1,177 and 1,131 snaps. Abel King and Rory Lawson took the main corner jobs. Jackson still played 931 snaps. Boyd threw for 4,544 yards, 41 touchdowns and five interceptions. Bayou used pick 37 on TE Orlando Carey. The one-year club selected QB Bennett Buckley at 37 while Boyd threw for 4,897 yards, 41 touchdowns and twelve interceptions.

## What the replacements cost on the field

Average change in scoring margin per game when the same Bayou team faces the same opponents. Parentheses are 95% intervals from resampling the eligible weekly fixtures.

| Substitution on the original roster | Four-year bid, 15 fixtures × 48 seeds | Guaranteed year, 14 fixtures × 48 seeds |
|---|---:|---:|
| QB room only | +4.55 (+3.72 to +5.28) | +4.51 (+3.63 to +5.36) |
| OT, OG and CB rooms only | −1.96 (−3.03 to −0.93) | −2.82 (−3.89 to −1.69) |
| QB, OT, OG and CB rooms together | +2.72 (+1.29 to +4.15) | +2.74 (+1.78 to +3.70) |

All 51 observed weekly gamebooks reproduced every event, score and individual player line before substitution. Each paired game used the original home field, opponent, staff and seed. Player identities, depth and availability on the alternative came from its real roster in the same calendar week. The original team kept its number of slots at every position. Any unused last reserve slot retained its original eligible cover. A fixture was excluded when an athlete would appear on both clubs. The complete 2030 seasons also included different drafts, opponents’ signings, injuries and staff decisions. [Gamebooks](actual-weekly-gamebooks.tar.xz) · [Four-year game pairs](planned-field-pairs.json) · [One-year game pairs](one-year-field-pairs.json)

## Four full seasons

| 2030 choice | 2030 wins | 2031 wins | 2032 wins | 2033 wins | What happened at QB |
|---|---:|---:|---:|---:|---|
| Three other starters | 8 | 17 | 12 | 8 | Grant threw for 4,125 and 4,101 yards in years two and three on his $1.850M rookie contract. |
| Boyd for four years | 15 | 11 | 8 | 12 | Boyd threw for 4,857 in year two. A Week 5 injury with 22 weeks’ expected recovery limited year three to 1,309. He returned for 4,713 in year four. |
| Boyd for one | 12 | 12 | 11 | 11 | Boyd had no club at the end of the next three regular seasons. |

Bayou’s three acquisitions had genuine football value. So did giving Boyd a funded choice. The affordable drafted passer, the veteran’s future guarantees and time missed all changed the longer-run decision. These are three simulated career paths. The paired comparisons above measure the immediate starting-lineup tradeoff. [The paid years, employment histories and medical record](three-more-seasons.json)

## Replay

The [original unmodified career](bayou-2030-before-bids.career.xz) is seed 551783 at spring 2030 before the first bidding round. Uncompressed SHA-256 is `2943edb4d4dea201ff4ee08c93b68889fc4ad64ed0a2e99ca2d28a8b6906b7ed`. The game source is `1f037bd86603e0bd01f9e54157661619bc1a1764`. The [study-only patch](compare-a-real-commitment.patch) records the true weekly plans and applies the two explicitly selected spending choices only to the named club and saved round. It contains no general signing recommendation.

Apply the patch to a checkout of that revision and build its Windows engine. From this directory run the following.

```powershell
python -B play_spring.py C:/trial/engine/PersonnelEngine.exe control work/control
python -B play_spring.py C:/trial/engine/PersonnelEngine.exe planned work/planned
python -B play_spring.py C:/trial/engine/PersonnelEngine.exe one-year work/one-year
python -B paired_results.py planned-field-pairs.json
python -B paired_results.py one-year-field-pairs.json
```

To generate pairs again, compile `four_starting_rooms.swift` with a testable PersonnelCore at the same revision. Pass the control gamebooks directory, alternative gamebooks directory, repetitions per fixture and an output filename. To continue a career, run `play_next_season.py` with the same engine, the previous season-end career file, and a new output directory.
