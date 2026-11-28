# From game design to an iPhone release

## Current phase · Design together

Use the [whole-game design](game-design.md) as the working agreement. Walk through two jobs with the same ownership target and different rosters, then follow a career through a dismissal and a new opening. For each major choice, establish what the GM knows, what the coaches control, what the GM gives up and when they can tell whether it worked.

Before implementation, settle the launch feature list and write down the rules that cross multiple systems. Examples include when a traded contract changes hands and how a coverage disguise appears in a scouting report. Work through a cap ledger, a draft board and a game recap on paper. Discuss design questions in chat and record decisions in the design. Agree on the resulting design revision before opening implementation milestones.

## Proposed build order after design review

| Piece | Outcome when built | Evidence that it works |
| --- | --- | --- |
| 1. Football behavior | Run a fixed set of downs with fictional players, assignments, matchups and a readable event record. | In repeated paired scenarios, a deep-preferring QB behind a weak line takes more sacks on average than the same QB behind good protection. Hold preference fixed and change accuracy, recognition or separation independently. Verify the expected mechanisms and exceptions. A quick passer still suffers an immediate protection loss. |
| 2. A complete game | Resolve drives, turnovers, field position, special teams, substitutions, clock, penalties, overtime and a final score. | Fast sim and watched play produce identical results from the same starting state and seed. Reconcile the scoring summary and player totals to the recorded plays. Exercise late-game decisions. |
| 3. One GM week on iPhone | Fill a roster vacancy, edit the depth chart, watch the staff deploy those players, inspect snaps and restore the save. | Promote a healthy backup to QB1 and verify he starts. Hold the chart fixed, change the coordinator and check how routes, protection and usage change. Verify the saved order survives a temporary substitution and a reload. Test portrait, large type and VoiceOver along this path. |
| 4. One offseason | Scout a class, make a draft trade, tag or extend an expiring player, bid against rivals and make cuts under the cap. | A scout's report survives draft night. A prospect can join two different depth charts with different paths to playing time. Teams and players can walk away from a deal. Cap charges and traded picks reconcile after a save. |
| 5. A living league | Complete a regular season and playoffs with rival transactions, injuries, player growth and staff changes, then start the next year. | Simulate many careers, including at least 30 consecutive seasons in one save. Check schedule balance, valid rosters, draft supply, cap solvency, plausible stat distributions and team turnover at the top. |
| 6. Dynasty and release | Add job mobility, history, retirement, onboarding and distribution. Give testers a build that supports a whole career. | A tester finishes an offseason without guidance, can name a player whose style changed a roster decision and can recover a saved career after updating the app. |

Each piece ends at a point where a football decision can be inspected. If a later piece exposes a bad assumption, record the design change alongside the implementation.

## How to test the football claim

Set up copies of the same offense and defense. Give two QBs equal ability and different willingness to wait for a vertical window. Cross that with two levels of protection. Repeat the four scenarios against the same sequence of coverages and rush opportunities. Keep throw accuracy, receiver skill and play calling fixed for this comparison.

Track deep looks per dropback, deep attempts per pass, early pressures per dropback, sacks per pressure, first downs, turnovers and gains of 20 or more yards. Count a sack in the dropback denominator. Save plays in which better protection changed what the quarterback could attempt. Stronger protection should let the deep passer access more late windows. Changing only his placement should affect the value of those throws. A QB who senses pressure and finds an outlet should soften the sack cost.

Repeat with a weak receiving corps and a defense that caps vertical routes. A deep style should have recognizable upside and downside across matchups. Blind playtests should ask which choice the player would make next and which observed plays led them there. Numbers and outcomes for tuning come from design review and playtesting.

## Paper checks for hiring and free agency

- **Vacancies.** Generate three plausible playoff mandates, then inspect each club's recent record, pick ledger, staff and cap. Check whether a player can argue for different first moves within the same owner mandate. Repeat with a rebuild that already owes picks.
- **Coaches.** Give two coaches who both prefer vertical passing the same QB, line and defense. One keeps the tight end in protection and the other releases him as an outlet. Trace the rush, available targets and quarterback decision. Then injure the starting tackle and compare how each staff responds.
- **Valuation.** Compare two similarly graded receivers with the same yardage decline. One lost catchable targets after a QB change, the other lost separation on a stable offense. Compare bids, guarantee size and the evidence behind the difference. Repeat with a productive lower-graded receiver and a tiny sample of routes.
- **Market and player choice.** Keep the receiver and his evidence fixed. Remove a rival bidder, then remove the best replacement instead. Compare the offers that actually materialize. Give the same offers to a young receiver seeking another payday and an older one prioritizing guarantees. The selection and explanation should fit the player's circumstances.
- **Contract accounting.** Walk through the same three-year contract with each loading choice, then release or trade the player after year one. Reconcile guarantees and both teams' cap previews. Walk a tagged player through extension and deadline outcomes.

## Proposed Mac and Apple workflow

Use Swift for the football and league rules, with a SwiftUI iPhone interface. Keep game rules independent of the interface so a Mac can run large season simulations. Reproducible seeds, versioned saves and a common event log let the team reproduce a reported sequence of plays. The public repository holds source, original design material and fictional test data.

During implementation, run the app in Xcode's iPhone simulator, then verify touch, performance, VoiceOver and save/resume on a physical phone. Choose the app's final name and bundle identifier before registering it for distribution. The Apple Developer team can sign builds and distribute betas through TestFlight once the career loop is ready for testers. [Running on a simulator or device](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) · [TestFlight](https://developer.apple.com/testflight/)
