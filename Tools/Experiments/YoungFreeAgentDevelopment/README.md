# Young free agents before two development reviews

What could Cedar Falls see before guaranteeing $39M to 24-year-old quarterback Maxwell Malone? Its scout estimated his present overall at 73–89. He had no 2029 regular-season snaps but had completed 19 of 32 preseason passes for 252 yards and three touchdowns. His market card gave a prior-season work log. It showed no two-year projection for a young professional quarterback.

## The same signed deal, two depth charts

| Quarterback | Original report and signed deal | 2030 and 2031 attempts at original QB2 | Attempts after choosing QB1 |
|---|---|---:|---:|
| Maxwell Malone, age 24 | 73–89, competing to start. Two years at $26.30M per year with $39M guaranteed. | 11, 0 | 596, 459 |
| Connor Dixon, age 24 | 81–85, starting workload, 993 recent position snaps. Two years at $39.50M per year with $55M guaranteed. | 53, 13 | 685, 640 |

The first-place assignment was the ordinary signing-result action to move the quarterback ahead of Benjamin Okoro. A save and reload preserved each decision. The same recorded agreement, player and initial league underlie both depth charts for each passer. Injuries, repetitions, club results and later personnel decisions then diverged.

* Malone stayed at QB2 on the original chart. His club recorded no clear change at either review. At QB1 it observed improved coverage processing after the first season, then improved ball placement and quicker pocket timing after the second.
* Dixon’s original chart produced an observation of improved placement in the first year and no clear change in the second. The starter path produced two placement observations. In the internal measurements his coverage-processing rating already exceeded 97 of 99 at the offer. An unconditional promise of substantial improvement in that trait would have failed.
* Cedar Falls knew former WR Anthony Hall at 98 overall from its own roster. He accepted a three-year $36.50M-per-year deal with $76.50M guaranteed in a six-club contest. The club recorded 181 and 248 targets and improvement in coverage reads both years. His displayed overall reached 99 after the second review.
* Outside WR René Roberts was graded 82–86 before signing for $23.50M per year over two years, with $35M guaranteed. He received 102 and 151 targets. His employer observed improved coverage reads, then catching.

Some GMs in these paths were dismissed after year two. The outgoing club’s private development review is retained in the QA receipts. The incoming GM did not receive the former employer’s observations. [Six actual offers, prices, original files and subsequent work](six-signed-decisions.json.xz) · [Private reports at both reviews](archived-reviews.json)

## Check the outside clubs

For each of the four original free agents, all 32 clubs were evaluated separately. Exactly one club knew each overall grade. The remaining 31 clubs saw seven different ranges for Dixon, 25 for Malone, six for Roberts and six for Hall. Cedar Falls included the previous employer’s private observation for Hall. The other clubs received public film. Changing only the random seed used for subsequent development left all 128 grade reads, private observations, salary estimates and planned rival bids identical. Some teams make a poor estimate. Six of the outside ranges missed Malone’s current grade of 72. [Complete observer results](all-observers.json)

Green Bay’s quarterbacks coach Tom Clements described how the club used Jordan Love’s practice and preseason work to form expectations and then checked them against regular-season play. Love also described learning through scout-team practice while on the bench. A backup can develop while an outsider has little official film. [Coach’s account](https://www.packers.com/news/jordan-love-s-play-has-confirmed-packers-projections) · [Player’s account](https://www.packers.com/news/packers-qb-jordan-love-reflects-on-his-time-as-aaron-rodgers-backup-oct-22-2025)

## Replay

The frozen installed Windows game had SHA-256 `6943a7a9c212f329798dbdd792eeccdad174a05584ccdfcffee88a49e10840e9`. Use the [unmodified seed-551783 spring before bidding](https://github.com/MPags02/sunday-personnel/blob/ea5c5e3ae54a2a60e5665094995e0b97bc0a29b6/Tools/Experiments/BayouStartingJobs/bayou-2030-before-bids.career.xz). The user manages Cedar Falls, club 2. Each invocation opens a private copy.

```powershell
python -B two_reviews.py C:/game/engine/PersonnelEngine.exe bayou-2030-before-bids.career.xz Malone
python -B two_reviews.py C:/game/engine/PersonnelEngine.exe bayou-2030-before-bids.career.xz Malone --promote
```

Repeat with `Dixon` for the second passer. Use `Hall` and `Roberts` without promotion for the receivers. Compile the two Swift observers against a source-matched testable PersonnelCore. They read a standard save directory. `check_observers.swift` takes an output filename, and `read_review.swift` takes a player ID.

## Which two-year comparison holds up?

Five ordinary league careers supplied 578 different quarterbacks first observed from ages 22 through 25, with two complete subsequent regular seasons for every participant. The measures are official pass attempts and the change in the coverage-processing attribute at those two springs. GMs can separately see the workload and their own coach's observations. Hidden attribute values here are for auditing the population.

| Sample | 0–50 attempts | 51–399 attempts | 400+ attempts |
|---|---:|---:|---:|
| Three reference leagues | 247 QBs, +0.77 | 52, +1.64 | 113, +4.01 |
| Two held-out leagues | 92 QBs, +0.88 | 23, +1.99 | 51, +4.35 |
| Entering free agents in the reference leagues | 169 QBs, +0.25 | 9, +1.82 | 4, +3.21 |
| Entering free agents in the held-out leagues | 64 QBs, +0.29 | 2, +1.51 | 2, +2.83 |

Each cell gives the count and median change. A player enters the all-QB cohort at his first eligible spring. The separate free-agent analysis enrolls him at his first eligible spring without a club. These entries may occur in different years. The three reference leagues had nine spring observations each, seeds 351183, 683947 and 219607. The other two leagues, seeds 714229 and 930541, had seven each. The 0–50 and 400+ boundaries and the rounded +1 and +4 reference medians were chosen before evaluating the two held-out leagues. Only six free agents in the five leagues went on to record 400 attempts. The all-QB comparison describes development among players with each *actual* workload. It supplies neither the odds that a signing wins a job nor an individual's ceiling. Repetitions, teaching, health and existing skill all affect the result.

The seven- or nine-spring collector uses ordinary Windows actions and can replay each seed. The compact archive includes all spring ages, roster/unsigned status, actual coverage-processing rating and preceding official regular-season pass attempts for every listed quarterback. Its first field is player ID. [Collector and analysis](cohorts.py) · [Five complete league cohorts](five-league-quarterbacks.json.xz)

```powershell
python -B cohorts.py report five-league-quarterbacks.json.xz
python -B cohorts.py collect C:/game/engine/PersonnelEngine.exe seed-714229.json.xz 714229
```

## Reopen the signed comparison

The trial adds the all-QB comparison to the ordinary offer screen and files it only for a completed, eligible spring signing. After each review the file reports the actual number of regular-season attempts across that two-season window. It remains separate from the employer's private review and gives no personal growth estimate at intermediate workloads.

On the source-matched f6279d8 game, Malone accepted two years at $26.30M with $39M guaranteed. He attempted 11 then 21 passes when he stayed at QB2, or 535 then 668 when the GM moved him to QB1. Reopening the second review at another club gave the workload and public film. The previous employer kept its private coaching observations. After omitting only the added signing-comparison record, the complete decoded career matched the unmodified game at all four reviews. This includes every roster, deal, official game book, injury and development finding. The earlier released-game study above used a different version of the on-field simulation.

Dixon again signed for $39.50M per year with $55M guaranteed. Hall drew six bidders and chose Cedar Falls for three years with $76.50M guaranteed. A separate $750,000 Malone proposal drew a counteroffer and left him unsigned. Those three ordinary rounds completed 65, 66 and 64 new signings respectively. The original game and the trial agreed on all bids and executed contracts. On a 410 × 520 Windows offer window all controls fit in the initial view. [Trial source](https://github.com/MPags02/sunday-personnel/commit/fde91e79a49aadbd24b11495d9fb851dd89041c7) · [Actual offers, yearly outcomes and viewport](trial-signing-and-review-receipts.json) · [Complete-career equality check](compare_reviews.swift)

Replay the two seasons on an engine containing the trial, or import the [already completed spring-2030 signing and second review](malone-after-two-reviews.career.xz). Decompress the download to a file with the .career extension. Accept an available job if the save opens at dismissal, then open Cedar Falls, Maxwell Malone and Development. His spring-2030 entry shows 1,203 official attempts.

```powershell
python -B two_reviews.py C:/game/engine/PersonnelEngine.exe bayou-2030-before-bids.career.xz Malone --promote --check-outlook
```

The refreshed game with the punter-price and receiver work also replicated the population comparison in the same two held-out leagues. In the 0–50 group 129 young QBs gained a median 0.88 points. Among 60 QBs with at least 400 attempts the median was 4.33 points. Market entrants in those groups numbered 71 and two respectively.

## After the contract expires

The quarterback the GM promoted made 639 and 725 more regular-season attempts in 2032 and 2033. The CPU that took over Cedar Falls retained him on a three-year deal paying $25.016M per year with $37.524M guaranteed. His original comparison remained at 1,203 attempts across 2030 and 2031. In the other career, the GM allowed his deal to expire after 32 attempts. He remained unsigned and recorded zero attempts in 2032 and 2033. The reopened free-agent card preserved the 32. These careers diverged in ownership, opportunity and outcomes. Add `--four-seasons` to the replay above to follow one path past the original contract. [Two further regular seasons and contract decisions](after-the-first-contract.json)

A separate negotiation tested overlapping windows. Malone accepted a fully guaranteed $30.30M one-year contract in 2030. Returning to Cedar Falls as a reserve the following spring, he carried a known current grade of 73 and accepted two years at $10.90M per year with $17.44M guaranteed. The first comparison closed at 96 attempts. The second included 85 attempts so far. The compact trial keeps the matching league benchmark once across both dated contracts. In the actual Windows development report at 1024 × 680, the two files occupied 111.7 vertical pixels and fit. The previous version needed 44.9 pixels of scrolling. The underlying signing trial passed 665 native tests, and the compact follow-up passed 65 focused tests. [Both original offers and resulting files](consecutive-spring-deals.json) · [Compact source](https://github.com/MPags02/sunday-personnel/commit/cc480548092cd7dbae160be4fa14abba1f7704e5)
