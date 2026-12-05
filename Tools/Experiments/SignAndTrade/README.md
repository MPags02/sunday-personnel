# Cheap free-agent sign-and-trade audit

This observer checks the sign-and-trade loop through the regular game commands. It starts from the first available GM job, simulates that team's first season and opens retention and free agency. Each candidate starts from the same opening market, and an independent no-bid control settles the same round.

The held-out observer uses the existing secure-job option to keep the same GM and club through the first offseason, including on seeds where ownership would otherwise dismiss the GM. It reports which stage fails if a run cannot reach the market.

The candidate list uses the player's scouted grade and contract estimate. It takes healthy veterans aged 25 or older and quotes one year at 108% of the estimate rounded up to the next $50,000. The league cap divided by 64 limits the annual offer, and one fifth of each offer is guaranteed. The report keeps rejections and players who signed elsewhere in the denominator. The optional third argument changes the quoted percentage for a sensitivity run. The optional fourth argument selects a spring round from 1 through 6. For a later round, the observer settles the earlier rounds without a GM bid before making its matched copies. Summarize each round separately.

For each completed signing, the observer shops the player via the trade desk and tests each eligible single-pick offer against every rival. It executes the strongest offer according to the GM club's pick valuation and checks that the pick and player actually transferred. It compares the club's cap charge and pick count against the same round with no user bid. Pick values use game valuation units. Payroll and guarantees use thousands of dollars. One separately held veteran with a one-year deal at each observed position provides a comparison for ordinary trades.

The report identifies completed trades that increased the user's pick count while leaving their current cap commitments at or below the no-bid control. It also counts ordinary completed rival-to-rival trades from the preceding regular season. Keep those controls when comparing the same seeds before and after a market rule change.

For each completed trade, the buying club's scout estimates the player's workload and projects the best healthy same-position free agent still on the market whose estimate fits the club's signing room. The no-bid control shows whether the traded player would have signed in that round and at what annual salary. An affordable estimate identifies an alternative the club could pursue. A signing also depends on the player's acceptance and the club's search.

## Baseline on `866308fb`

Across three spring markets, 25 of 36 quoted players signed with the GM's club. The observer completed a trade for one pick with 16 of those 25 signings. All 16 added a pick while leaving this year's committed cap charge equal to the no-bid control. The 16 alternatives each started from a copy of their opening market. They measure independent opportunities and do not measure how many times one club can repeat the loop in the same spring.

The three preceding seasons recorded 17 completed normal trades between rival clubs. Six of seven incumbent comparison players also drew at least one pick offer. The next comparison should measure offers for those incumbents, ordinary rival trades and immediate sign-and-trade returns under the same market seeds. [Baseline counts and completed trades](baseline-results.json)

The buyer-context replay reproduced all 16 trades and the original baseline counts. Every buyer projected at least a 60% role for the acquired player. Two buyers had an affordable same-position free agent within three projected grade points. In the same round without the GM's bid, four of the 16 players signed with a different club from their trade buyer. The other 12 remained unsigned that round. In two of the completed trades the importing club assumed a salary above its own estimate and paid a pick as well. Giving the short contract an automatic production premium can explain those offers even when the buyer has a real opening. [Buyer context and alternatives](buyer-context-results.json)

## Trial pricing on the three development markets

A club acquiring a freshly signed one-year deal uses its own projected contract surplus as the trade value. For an unextended signing, this applies in the signing week and through the first regular-season kickoff after a spring signing. The standard player price applies after that period and when the player has signed an extension.

Both arms made 36 offers and signed 25 players with the GM's club. Immediate picks gained at zero additional cap cost fell from 16 to zero. The same three preceding seasons recorded 17 ordinary rival trades in each arm, and six of seven incumbent comparisons drew a pick offer in each arm. All 15 focused trade checks passed, including the signing week and opening-week regression. These development results cover the original engine revision and the experimental pricing branch. [Paired development results](development-price-results.json)

## Reserved-market results

Three independent markets made 36 offers and signed 30 players with the GM's club in both arms. Immediate pick gains fell from 19 to one. Both arms kept all 20 ordinary rival trades and three of four incumbent pick offers. Seed 27613 ended with a dismissed GM and could not open the no-bid round in either arm. This first report uses 27614 in its place. The secure-job replay retains the three original seeds.

On the remaining transaction, 19 clubs offered a pick for Damian Ahmed under the original valuation. The baseline best return was a 2027 third-round pick. Under trial pricing, the only buyer offered a 2029 seventh-round pick. Its staff projected him as a full-time center and estimated his value at $7.65M against the $2.35M contract. Its best affordable alternative graded over 22 points lower. The signing and the trade still left the seller with an extra pick at no current cap charge. [Reserved-market results](reserve-market-results.json)

With employment protected, the original three reserved seeds completed. Seeds 27611 and 27612 reproduced all earlier rows in both arms. Seed 27613 added nine baseline picks and zero trial picks. Across the original set, immediate pick gains fell from 24 to one, with 30 GM signings, 22 ordinary rival trades and three incumbent pick offers out of four in both arms. [Original held-out results](heldout-price-results.json)

## Combined release preview

The cumulative Mac preview included the queued #261 depth bidding changes and the prepared #271, #274 and #277 changes in both arms. The single baseline repeat produced byte-identical output. At the standard 108% quote, the arms had identical candidates, signings, previously completed rival trades and incumbent pick offers in all six markets.

| Markets | GM signings, each arm | Baseline immediate picks | Trial immediate picks |
| --- | ---: | ---: | ---: |
| Development, 108% | 24 | 17 | 1 |
| Held out, 108% | 34 | 27 | 0 |
| Two markets, 100% | 16 | 13 | 0 |
| Two markets, 120% | 21 | 16 | 0 |

The six standard-quote markets kept 65 ordinary rival trades and eight incumbent pick offers out of 11 in both arms. The remaining development pick was a 2029 seventh. The buyer projected a full-time job for the linebacker and valued him at $9.75M against his $3.35M deal. Compare the public engine tree with this preview before queueing. [Paired release-preview results](combined-release-preview-results.json)

## Late spring with declining veteran asks

This preview adds the declining asks from #9 and #10. It uses the same three reserved seeds in each comparison. Before testing round six, both arms settle five rounds without a GM offer. Each candidate in the test round still starts from an independent copy of that market.

| Spring round and quote | GM signings, each arm | Baseline immediate picks | Trial immediate picks |
| --- | ---: | ---: | ---: |
| Round 1, 108% of staff estimate | 28 | 23 | 1 |
| Round 6, 108% | 36 | 30 | 2 |
| Round 6, 85% | 36 | 32 | 2 |

Both price rules had the same signing outcomes, the same 35 ordinary trades across the preceding seasons, and the same incumbent pick offers within each comparison. All remaining returns were seventh-round picks from clubs that projected a full-time role for the player. The cheaper round-six quotes produced the same two returns. The upcoming #301 retirement rule changes which unsigned veterans enter these markets. Verify the public engine after that change lands. [Paired late-market results](late-market-price-results.json)

## Waiting until the opener is over

A controlled check used the first job on seed 114. The club's first quarterback was on a $1M one-year spring signing with a $200K guarantee. The next club had one roster spot open after removing its first quarterback. The check assessed each pick across all rival clubs before the opener, then again after recording the first salary week and advancing the trade clock. The seller kept the $55K installment and the buyer would assume the remaining $945K.

| Pricing rule | Week | Buyer value | Feasible pick offers | Best round |
| --- | ---: | ---: | ---: | ---: |
| Opener-limited surplus | 1 | $8.512M | 15 | 3 |
| Opener-limited surplus | 2 | $24.401M | 18 | 2 |
| Surplus for the signed season | 1 | $8.512M | 15 | 3 |
| Surplus for the signed season | 2 | $8.039M | 15 | 3 |

The revised rule checks the signing's season and terms, so the same one-year signing keeps its surplus valuation as the club earns salary. The buyer's projection still sets the value of the remaining weeks. All 15 focused trade tests passed on `782d57ff`, including camp, the opener, the earned salary in Week 2 and the legacy path with no matching signing receipt. This controlled trade-window check should be repeated on the public base with the late-market comparisons before queueing.

## Preview with retirements and recent-cut protection

The next projection includes #261 and #303 depth valuations, #271 adjusted caps, #301 free-agent retirements and #308 limits on a club re-signing its own recent cuts. It measures the queue before #272's candidate, with #305's pairing change pending integration. Repeating seed 27611 at the usual first-round quote produced byte-identical output. [Projection revisions, case rows and source hashes](projected-tail-market-results.json)

| Spring round and quote | GM signings in each arm | Immediate picks at no added cap, control | Immediate picks at no added cap, candidate |
| --- | ---: | ---: | ---: |
| Round 1, 108% | 30 | 22 | 1 |
| Round 6, 108% | 36 | 33 | 2 |
| Round 6, 85% | 36 | 35 | 5 |

The preceding seasons had 12, nine and 11 completed rival trades on the three seeds under each rule. The number of incumbent players receiving a pick offer stayed at four, six and six in the three market conditions. Seeds 27611 and 27612 had identical signing and incumbent offer rows in each matched condition. Seed 27613 had different candidate, signing and incumbent rows after the preceding season, so its market comparisons include those roster effects. Each of the eight remaining trade cases returned a sixth- or seventh-round pick and had a buyer role above 86%. The buyer check found each case had no affordable healthy alternative at the same position in the remaining pool.

On the controlled Week 2 check, the original price rule let the buyer offer a second-round pick both before and after the first salary installment. The new rule kept the best offer at a third-round pick on both sides of the opener. All 15 focused native trade tests passed on `eaa6c9c6`. The exact public release run remains the comparison for queueing.

## Reproduce

Build the release module from the same worktree as the observer and choose a fresh scratch directory. The observer keeps career changes in memory.

```sh
study=Tools/Experiments/SignAndTrade
scratch=/absolute/path/to/sign-and-trade-scratch
swift build -c release --scratch-path "$scratch" --jobs 1
build=$(swift build -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$build/Modules" "$study/main.swift" \
    "$build"/PersonnelCore.build/*.swift.o -o "$scratch/sign-and-trade"
for seed in 27601 27602 27603; do
    SWIFT_DETERMINISTIC_HASHING=1 "$scratch/sign-and-trade" "$seed" 12 > "$scratch/$seed.json"
done
python3 "$study/summarize.py" "$scratch/27601.json" "$scratch/27602.json" "$scratch/27603.json"
```


## Released b113 comparison

The control used public `aa60c872`. The candidate used the same engine with the one-year buyer pricing change at `a69903f1`. Both arms used market seeds 27611 through 27613 and up to 12 quotes per seed and condition.

| Spring round and share of staff valuation | GM signings, each arm | Pick gains at zero added cap, control | Pick gains at zero added cap, candidate |
| --- | ---: | ---: | ---: |
| Round 1, 108% | 24 | 20 | 0 |
| Round 6, 108% | 36 | 34 | 1 |
| Round 6, 85% | 36 | 36 | 4 |

The preceding seasons produced 34 rival trades in each condition and arm. The same number of incumbent players drew pick offers in each condition. All five remaining candidate trades filled a projected full-time job, and each buyer's staff found zero affordable same-position alternatives. The exact replay passed all seven tests of one-year buyer pricing, contract terms, Extensions, and trade offers. The release equivalent is queued at `ca8df6b1`. [Hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47464423851) · [Counts and completed trades](released-b113-market-results.json)
