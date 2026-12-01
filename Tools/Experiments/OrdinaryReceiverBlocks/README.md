# Outside receivers on ordinary running plays

The starting point is public runtime `cfc894e9728bb89c11197685333aa390f115e68e`. The study changes no production code, player grades or saved rosters. Its counterfactuals live in the native observer's two temporary copies of the home depth chart.

## Matched games

Link `main.swift` against the release PersonnelCore module and library. Run the observer with seeds `168817 507301 640239 5137 33804 84217`. It signs the first opening and plays each of the 272 regular-season fixtures per seed with the planned clubs. The home team's first or second outside receiver alternates by fixture. His power alone changes from 50 to 90. Both arms have the same players, game seed, clock, calls and injuries up to their first differing PlayEvent. The comparison stops there, including for differences outside the running game. It counts only ordinary non-motion RB carries where the changed receiver occupied outside slot 7 or 8 in both arms. Sweeps, options, sneaks, roster differences and subsequent snaps go in other categories.

For example, seed 168817, fixture 167, Q1 8:40. Redwood City back Ellis Lawson ran wide zone to the outside. When WR Noel Sanders was weaker, Granite Coast CB Solomon Cook got the first hit and Lawson gained four. When Sanders was stronger, Brandon Douglas reached Lawson first and he gained five. The expanded film names the ballcarrier and first defender for each version. It omits Sanders and his matchup in both.

On the same calendar, fixture 90, Q1 13:09, WR Darius Blake's matchup with Blue Ridge CB Joshua Garza changed an inside run, too. With the weaker receiver Garza tackled Jack Marshall after five yards. With the stronger receiver Remy Davenport made first contact, Marshall broke his tackle and gained 16 on second-and-six. The eleven extra yards include Marshall's broken tackle.

The raw output includes every first-difference count and up to 12 named changes per calendar. The name check covers the structured blocker ID, detail and expanded film in both arms. A name appearing in this check can be incidental and does not establish an assignment or an official block.

## Normal Windows jobs

From a checkout of the study, run each command with a new output directory.

```
python Tools/Experiments/OrdinaryReceiverBlocks/season.py path/to/PersonnelEngine.exe /tmp/open-job-168817 168817
python Tools/Experiments/OrdinaryReceiverBlocks/season.py path/to/PersonnelEngine.exe /tmp/open-job-507301 507301
```

The script signs the first job, plays the 18-week schedule, opens full film and the two players' box entries, and reopens the career. The two jobs produced eight ordinary carries where a named outside CB made first contact opposite a real WR. All eight correctly list the corner's first contact. None names the receiving assignment in the expanded game film. In week six of seed 168817, the expanded Samir Buckley snap file shows teammate Gabriel Boyd's three-yard outside run and Mill Creek CB Dallas Clarke's tackle, with no entry for Buckley's assignment. Alignment alone does not prove he held the block.

## Football reference

Todd Gurley credited Robert Woods, Cooper Kupp, Brandin Cooks and tight end Tyler Higbee for creating rushing lanes. This is direct evidence of receivers' run-game roles. The study does not turn proximity into official blocking grades or establish a league block rate. [Los Angeles Rams](https://www.therams.com/news/gurley-appreciates-teammates-for-creating-run-lanes)

## Tested film change

The [five-file source and regression](https://github.com/MPags02/sunday-personnel/commit/8cd0721ce94c2a662dfe54636efc0dbdbcb7446c) are cumulative from `cfc894e9728bb89c11197685333aa390f115e68e`. The identical original patch is in `film-the-receivers-block.zip` (unpacked SHA-256 `20e5ac86d1bbdc5233924bc2c91e5f7ebfcb8fb5cde816708cf89f908cd04cf4`).

On an ordinary non-motion handoff with a first contact, an outside CB must have a route to the ball at least a yard earlier without the modeled WR block. The comparison uses the same player's starting alignment, running path, release, speed and acceleration. It removes only the existing delay from that receiver's stalk, including any prior downfield movement during the delay. The chart names the earliest qualifying matchup and distinguishes the corner shedding to reach the back from another defender getting there first. Headline, tackle allocation, runner credit and earlier gamebooks stay intact. Open breakaways and short-yardage packages use other models and do not gain this fact.

On the Darius Blake play the chart distinguishes both branches. The Noel Sanders play stays uncharted because the change in the corner's access was below a full yard. The final spot includes the back's work after contact. `follow.swift` replays those four variants on either runtime; its candidate output is in `paired-matched-plays.txt`.

Six focused native tests passed. The [independent game/box digest](https://github.com/MPags02/sunday-personnel/blob/78fe69faaa9eed842d471301eac7919e208fd11d/Tools/Experiments/WhoCommittedTheHold/calendars.swift) matched all 127,313 plays and individual boxes on 816 completed games, seeds 168817, 507301 and 640239. Two signed and reopened Windows jobs independently matched all 34 complete gamebooks after removing only the optional block field, 3,008 player game lines, 3,252 player season lines and each league's injuries and random state. Reopening their last pre-chart games on both engines returned the same 330 expanded film rows. On the 34 new games, 23 receiving assignments delayed pursuit and six corners shed to reach the back.

```
python Tools/Experiments/OrdinaryReceiverBlocks/reconcile.py path/to/original/PersonnelEngine.exe path/to/new/original-saves 168817
python Tools/Experiments/OrdinaryReceiverBlocks/reconcile.py path/to/trial/PersonnelEngine.exe path/to/new/trial-saves 168817
```

Redirect those two JSON results to files and pass them to `compare_jobs.py` followed by the original engine, candidate engine and original job's `.career` file. Repeat with seed 507301. `film-after-*.json` includes both signed-season gamebook and season-line digests and every added optional fact.
