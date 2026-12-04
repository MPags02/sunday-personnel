# Spring bidding order

The audit follows six regular-season careers into the spring market and tracks all six bidding rounds. The GM submits no offers. For each rival, a copy of the career applies the engine's scouting refresh, job order and cap check to identify the first funded bid in the opening pass and the highest-ranked running-back search with a funded bid. The unmodified career then settles the round. Its transaction order supplies each rival's first signing, and the signed player IDs reconcile against departures from the free-agent pool. [Issue #318](https://github.com/MPags02/sunday-personnel/issues/318)

The issue title calls the 69% observation a first signing. Its description calls it a first job. The #213 investigation ran on `376990e`, when the planner selected jobs by score and appended searches in position order. The later #7 change sends offers by the club's bid score and accounts for salaries already offered in the same pass. Both published #318 comparison engines include #7. For the release replay, `openingPlannedSearches` counts each club's highest-ranked active search before checking room. `firstRoundClubJobs` counts the first funded bids, and `firstSpringSignings` counts contracts that actually settled. [Historical #213 findings](https://github.com/MPags02/sunday-personnel/issues/213#issuecomment-7339366194) · [#7 ordering change](https://github.com/MPags02/sunday-personnel/commit/9b13808883d23608cbc68121db15c1d2bd8107ec)

A punter job is vacant when the club's active and returning roster has fewer punters than its starting requirements. In leagues where the first bid goes to a punter and the club also has a funded running-back search, the report compares their bid scores, annual terms, projected roles and appeal relative to the agent's ask. The productive-back cohort includes healthy backs on the opening spring market who rushed for at least 1,000 yards in the previous regular season. Their IDs follow them through the final round.

Use the landed #261 revision for the release comparison. The initial projection `a4c78831` includes the #261 depth-gain formula, #303's full-room check and b113's veteran ask and retirement changes. Those dependencies can affect which players and jobs enter the market.

## Projected release results

All 36 spring rounds reproduced across two runs with the engine's round labels reconciled. Among 187 rival clubs across six calendars, punters drew 15 first funded bids (8.0%) and nine first signings (4.8%). Running backs drew 13 first bids and 19 first signings. Eight productive running backs entered the spring market. Two were a club's first bid, three were a club's first signing, and all eight signed by round four. [Per-round counts](projected-results.json)

A follow-up on the same engine recorded the highest-ranked search before funding. All 187 rivals could fund a bid at that search's position. Punters were first in the plan for 15 rivals and running backs for 13. The observer reproduced every previous funded-bid and signing count. The choice of measuring planned searches, funded bids or completed signings does not explain the gap between this replay and the reported 69%.

Twelve of the 15 punter-first clubs already carried a starter at the position. Three punter-first clubs also had a funded running-back search in that opening pass. In those three paired comparisons, the median punter bid score was 2.12 at $3.06 million per year, compared with 1.54 at $7.88 million for the back. Their median appeal relative to the agent's ask was similar, 1.25 and 1.25. Twenty clubs entered spring with a vacant starting punter job. The 15 early punter bids therefore included both vacancies and potential upgrades. The three paired bids provide a small comparison of both players' availability and cost.

This projection tests #261, #303 and b113 together. The release comparison will rerun these six seeds on the landed tree before setting any further bid weights.

## Earlier public-engine control

The same six seeds on `c0100fe0` preserve the same GM choices and 187 rival clubs. Punters drew 12 first funded bids (6.4%) and nine first signings (4.8%). Running backs drew 10 first bids and 20 first signings. All nine productive backs who entered that market signed, and six were their club's first signing. In both sources the same seed supplied ten of the early punter bids. On the other five seeds the earlier source recorded two first punter bids and the projection recorded five. The sample places the earlier and projected engines well below the issue's historical 69% observation. Attribution of the historical gap requires the original engine and inputs. [Earlier public-engine results](before-261-results.json)

### What drove the concentration in one calendar

In seed `31812`, the earlier engine's 10 first bids went to three punters. One punter drew seven of those bids, six from clubs that already had a starter. The same punter drew five of the projected engine's 10 first bids, all from clubs with a starter. His median projected grade among those bidders was 97.97 on the earlier engine and 99.48 on the projection. The projected engine's 10 bids went to four punters. In both replays four clubs made a punter their first actual signing in this seed.

The `openingPunterDemandBySeed` rows group first funded bids by target and show who signed him in the opening round. They also track open starting jobs and terms for each group of bidders. This shows how repeat interest in a few highly rated players and competition for the same contract can raise first-bid counts. The exact #261 release comparison still needs to separate that pattern from any recurring position-wide preference.

## Reproduce

```sh
study=$PWD/Tools/Experiments/SpringBidPriority
engine=/absolute/path/to/engine-checkout
scratch=/absolute/path/to/study-build
swift build --package-path "$engine" -c release --target PersonnelCore \
    --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build --package-path "$engine" -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$bin/Modules" "$study/main.swift" "$bin"/PersonnelCore.build/*.swift.o \
    -o "$scratch/spring-bid-priority"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/spring-bid-priority" 31801 31802 31803 31811 31812 31813 \
    > "$scratch/rounds.jsonl"
python3 "$study/summarize.py" "$(git -C "$engine" rev-parse HEAD)" "$scratch/rounds.jsonl" results.json
```
