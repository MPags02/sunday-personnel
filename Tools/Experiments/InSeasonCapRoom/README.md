# In-season cap room for unsigned veterans

The audit takes a snapshot before each of the 18 regular-season weeks and then lets the career advance normally. Each snapshot records every club's roster count, cap, committed payroll and cash room. The first appointment starts after a simulated prior season and offseason, so the league has an actual veteran market. The selected GM makes no offers. The rival count therefore covers the 31 clubs with automated signings. [Issue #319](https://github.com/MPags02/sunday-personnel/issues/319)

The candidate pool includes healthy unsigned players aged 25 or older with at least 200 recorded snaps in the prior season. Kickers and punters use a 30-snap cutoff. For each rival and veteran, the observer searches for the least expensive fully guaranteed one-year offer the agent would accept in that role. It converts that offer to the week's payable salary and compares it with position-specific signing room. Full rosters can have enough room for the salary. The observer separately checks whether an open slot exists and whether a legal same-position reserve release would make the signing affordable, using the released player's guarantee and the agent's new role forecast. It also tracks where even the prorated league minimum exceeds all rivals' position-specific room.

Recorded signings come from the career's actual transactions after advancing the week. Affordability describes the opening snapshot. Waivers, trades, agent choices, the timing of upgrade reviews and cross-position roster moves can all affect the result during that week. The same-position release calculation covers the club's chosen expendable reserve. The game also considers certain cross-position cuts during upgrade reviews. Existing conditional releases already include remaining guaranteed salary. The separate #274 branch adds contract restructures after #271. The NFL's veteran salary benefit applies to qualifying one-year deals for players with at least four credited seasons. Its cap charge uses the two-season minimum, so it is a targeted benefit tied to the league's service-based pay floor. [NFL Football Operations](https://operations.nfl.com/calendar-events/nfl-free-agency/contract-language#veteran-salary-benefit)

The upgrade audit applies the existing six-grade improvement and 60% role thresholds to the club's own forecast after a same-position reserve release. It separately compares the minimum acceptable offer with the club's annual valuation and the prorated charge with its signing room. At each week's opening snapshot, the observer runs the existing replacement planner when an upgrade review is due and counts veterans on its shortlists. Those shortlists reflect the player pool and lineup before waivers and roster preparation change that week's available jobs.

## Reproduce

Use the b113 release tree for the baseline. In advance of the release, `a4c78831` is the local projection carrying both the declining asks and the retirement rule. Record the exact revision of the engine before comparing the same seeds on the landed tree. The audit runs headless through Swift Package Manager.

```sh
study=$PWD/Tools/Experiments/InSeasonCapRoom
engine=/absolute/path/to/engine-checkout
scratch=/absolute/path/to/study-build
swift build --package-path "$engine" -c release --target PersonnelCore \
    --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build --package-path "$engine" -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$bin/Modules" "$study/main.swift" "$bin"/PersonnelCore.build/*.swift.o \
    -o "$scratch/in-season-cap-room"
SWIFT_DETERMINISTIC_HASHING=1 "$scratch/in-season-cap-room" 31901 31902 31903 > "$scratch/weeks.jsonl"
python3 "$study/summarize.py" "$(git -C "$engine" rev-parse HEAD)" "$scratch/weeks.jsonl" results.json
```

When linking against a source revision that includes #271, pass `-D ADJUSTED_CAP` to `swiftc` so the club payroll rows use the rollover-adjusted cap.

## Projected release results

Six careers on `a4c78831` produced 4,857 veteran-weeks and 3,348 rival club-weeks. The first development season reproduced byte for byte. Every sampled veteran had a quote affordable by at least one rival before a release. The median rival had about $1.24 million of cash room in development and $1.30 million on the independent calendars. About 46% of club-weeks were below $1 million in each sample. [Weekly and position-level results](projected-results.json)

| Observation | Development | Independent |
| --- | ---: | ---: |
| Veteran-weeks | 2,390 | 2,467 |
| A quote affordable only at clubs with full rosters | 1,565 | 1,878 |
| A rival quotes at least a 60% role | 708 | 556 |
| All rivals offering that larger role fall short on cap | 223 | 75 |
| An open roster spot, funded quote and 60% role coincide | 5 | 24 |
| Actual signings | 25 | 32 |
| Actual signings with a release | 15 | 24 |

On independent calendars, a same-position reserve release produced a funded offer at a 60% role in 632 veteran-weeks that lacked a funded direct opening at that role. Running backs accounted for 52 of those observations and one actual signing with a release. These are modeled opportunities, and end-of-week signings still depend on the club selecting that player, clearing its roster move and the player accepting. The landed b113 replay can test how much cap relief could help beyond the funded opportunities already created by a release.

The four scheduled upgrade-review weeks had 22 signings involving a release. Eighteen of those came in Week 1. Weeks 5, 9 and 13 combined had four such signings across 807 veteran-weeks, compared with 17 across 3,784 veteran-weeks on the other weeks. Those later rates are similar. Season-opening activity accounts for most of the scheduled weeks' advantage.

### Where the remaining upgrade options fall short

The same three independent careers reproduced their previous salary and signing counts with the added upgrade screen. Across 2,467 veteran-weeks, 27 passed the same-position grade and role screen at one or more rivals, yielding 81 club-player-week options. Of those options, 55 cleared both the annual willingness to pay and the remaining cash cap, 25 fell short only on cap, and one fell short only on the club's valuation. The 25 cap-limited options covered nine veteran-weeks. Each of those nine had another qualifying rival able to fund the same-position move. The ordinary planner's shortlist also includes cross-position moves and listed a study veteran in 32 veteran-weeks. [Upgrade funding results](upgrade-results.json)

The qualifying upgrade pool is small, and each observed candidate with a cap-short rival had a funded alternative. The released b113 tree is the next check before choosing a cap or roster-policy change.

For the 25 quotes that fit club valuation and fell short on cap, the prorated gap ranged from $24,000 to $4.175 million. The median was $1.875 million, and 10 of the 25 gaps were $1 million or less. These are individual club-player-week quotes. Each of the nine affected player-weeks still had a funded qualifying alternative.

### Open roster spots in the b113 replay

The b113 release also includes #317, which lets a rival with an open roster spot participate in in-season upgrade reviews. The observer reports open-spot candidates by the same six-grade improvement and 60% role screen and splits their quoted terms by cap affordability and the club's valuation. The existing same-position release counts retain their full-roster eligibility so the earlier results remain comparable.

The summary reports cap-only shortfalls for each roster path in thousands of dollars. The shortfall is the booked charge for the rest of the season minus the available signing room. The annual quote and club valuation still determine whether to include a shortfall.

The market's own pre-week shortlists are split by whether their offers carry a release. This includes cross-position releases. Separately, the end-of-week signing totals show which veterans signed without a release. The shortlist and transaction samples describe different points in the week, when waivers and roster preparation can change a club's options.


## Released b113 results

Six careers on public `aa60c872` recorded 3,348 rival club-weeks. The audit used the actual adjusted cap for each club, including rollover. Median room was $20.213M in development and $20.017M in the independent cohort. Across both cohorts, 411 club-weeks had less than $1M and zero were over the adjusted cap. All 4,680 veteran-weeks had at least one funded quote. Seventy-eight veterans signed, including 45 after a release. [Funding replay](https://github.com/MPags02/sunday-personnel/actions/runs/47465931122)

Of 144 veteran-weeks where every quoted starting job fell short on cap, 65 gained a funded starting role through a same-position release. After checking both paths for a qualifying upgrade, 17 veteran-weeks had a cap-only shortage at some club and three had no funded alternative. A cornerback in one of those weeks signed through the regular planner. The other two weeks concerned the same punter, the same club and an injured starter. The club's shortfalls were $250K in Week 16 and $168K in Week 17. Giving that club only enough additional current room made it shortlist and sign the punter in either independently matched week. [Cap-relief replay](https://github.com/MPags02/sunday-personnel/actions/runs/47466865902) · [Weekly and position-level results](released-b113-funding-results.json)

The observed failure is a temporary shortfall for an injury replacement. The contract-conversion preview currently offers rival restructures in spring. A targeted replay checks whether a real retained-starter conversion can fund the same Week 16 and 17 offers and leave later years funded. [Restructure feasibility replay](https://github.com/MPags02/sunday-personnel/actions/runs/47467570914)
