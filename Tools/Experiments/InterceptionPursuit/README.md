# Who can stop an interception return?

Run `python Tools/Experiments/InterceptionPursuit/pursuit_gamebooks.py path/to/play-by-play-and-rosters` using the five 2021–25 regular-season play-by-play and roster files named in the script. It measures the official named target, any members of the throwing team credited with bringing down the returner, credited return yards, the interception spot from the final play description, and the outcome. It excludes fouls, fumbles, laterals, two-point tries, unknown catch spots and interceptions caught in the opponent's end zone. The official play data and year-specific rosters come from the [nflverse releases](https://github.com/nflverse/nflverse-data/releases).

Some replay descriptions include an overturned catch point or touchback. Use the final ruling. For instance, Derek Carr's interception by Asante Samuel at the Chargers' two and Mac Jones' interception by Kamari Lassiter at the Texans' one both stayed in the field following review. Pittsburgh's Mitchell Trubisky was intercepted by Marcus Williams at the Baltimore one. The data flag says touchback, but Anthony Brown took Baltimore's next snap from its own one. No yardage was returned. This replay correction changes the earlier population by one. The corrected sample has 1,680 field interceptions and 211 in the defending end zone.

Of 211 end-zone interceptions, 158 became touchbacks. The catch occurred at the plane on 18 plays (seven touchbacks), one to four yards deep on 105 (75 touchbacks), and at least five deep on 88 (76 touchbacks). The interception yardage starts where the impetus of securing the ball ends. A defender running from five yards deep to his seven gains twelve return yards. A defender whose ball is dead before he ever leaves his end zone has zero return yards. [NFL Guide for Statisticians, page 21](https://efc.nfl.net/public/frequency-tools/SpectrumAnalyzerFiles/ARZ.pdf#page=21)

The NFL gamebooks identify the target among the tacklers on 410 zero-yard returns. In one such play Harrison Bryant brought down Mike Hughes on Kansas City's 42 immediately after Hughes intercepted the pass meant for Bryant. Other returns involve several offensive roles. Direct examples include Vernon Hargreaves gaining 18 yards before being pushed out and Pat Surtain II taking a goal-line interception 100 yards for a touchdown. [Texans game account](https://www.houstontexans.com/news/texans-defense-gets-pair-of-ints-vs-trevor-lawrence-in-2nd-quarter) · [Broncos film](https://www.denverbroncos.com/video/cb-pat-surtain-ii-intercepts-gardner-minshew-for-100-yard-pick-six-broncos-vs-raiders)

### Field returns

Six 272-game schedules used opening rosters and regular-season matchups. Seeds 168817, 507301 and 640239 were the development group, followed by 99113, 42607 and 301043. Both arms recorded the identical first interception in all 1,245 games with one. The check includes the passer, intended target, interceptor, quarter, clock, down, distance, field spot and target depth.

| Field interceptions | Public baseline | Pursuit experiment | NFL 2021–25 |
| --- | ---: | ---: | ---: |
| Sample | 2,397 | 2,398 | 1,680 |
| Zero-yard returns | 183 | 686 | 592 |
| Non-scoring gains of 14–19 | 0 | 179 | 127 |
| Losses | 0 | 17 | 12 |
| Touchdowns | 53 | 432 | 167 |

The experimental chase credited 694 receiver stops, 297 by tight ends, 234 by backs, 173 by quarterbacks and 272 by linemen. In a separate replay of the same 2,397 catches with fixed geometry and draws, replacing the interceptor's speed alone with 54 or 92 yielded 222 or 600 touchdowns. The three development and three held-out calendars produced 30/53 and 27/58 scores on linebacker picks behind the line. The observed NFL count was 12/45. The running angles remain a hypothesis. This arm is held.

### End-zone decisions

The independent candidate preserves the baseline field-return play unless a defender's original catching momentum takes him back across his own goal line. A late lead, the catch depth and nearby pursuers affect the decision. A live return starts at the end of the catching momentum. A player stopped in the end zone earns zero return yards. A catch in the field followed by momentum into the end zone can award the original catch spot. [NFL playing rules, Rule 11](https://media.nfl.com/content/dam/communications/Official%20Playing%20Rules/2026%20Official%20Playing%20Rules.pdf)

Six complete calendars produced 120 touchbacks, 42 non-scoring returns and two 100-yard scores on 164 interceptions in the end zone. Three field catches ended with the momentum exception. The league scored 65,981 points, compared with 65,967 on the same public calendars. The field-interception TD count was 52 versus 53. An independent sample of 192 fixtures compared every saved play field. All 176 games without an affected interception matched through the final snap. All 16 others matched through the play immediately before the first affected interception.

In a separate fixed-catch replay, 263/333 ended in touchbacks, including 22/47 on the plane, 85/114 one to four deep and 156/172 at least five deep. Of 87 attempts to come out, 17 were stopped before the runner reached the field. This replay used the existing score, quarter and snap time and assumed two opposing timeouts. Ordinary games used their actual timeout ledger. The final six replay seeds were 5137, 33804, 84217, 73919, 33713 and 142495.

Three signed, reopened Windows jobs reconciled both clubs' scores in all 51 games. Wes Quinn intercepted a pass intended for Remy Ellington on the plane and gained nine before Fernando Robinson stopped him. Malik Watson also tried to leave from the plane. Intended receiver Heath Holmes stopped him before he got out and the next offense started at its 20. In a separate filed fixture, Quentin Soto intercepted on his one, carried three deep by his original momentum and received the ball at his one.

### Replay

On Windows, build a release core with Swift Package Manager in each checkout. Run `build-observer.ps1 -Core <built-checkout> -Scratch <empty-folder> -Observer games` and invoke the printed executable with the seeds above. Choose `unchanged` for the play-by-play digest. Choose `field` or `end-zone` and supply `-Candidate <source-checkout>` with a **public-baseline** `-Core` to replay the same catches. Use the field-only candidate for `field` and the end-zone candidate for `end-zone`. The standalone Windows test is `python signed_returns.py <PersonnelEngine.exe> <new-save-folder> <seed>`. Its regular-season checks cover both final scores, turnover return yards, named tackles, player boxes, subsequent possession and the spot.

Run `python legacy_reopen.py <baseline-engine> <candidate-engine> <old-career-file>` to compare old archived and latest-game film. The unchanged 168817 public season produced nine identical interception entries in six film views after reopening with either engine. All four portable Swift observers reproduced their saved one-seed results. Commit IDs, base revisions and original patch hashes are in `sources.json`. The separate ZIPs contain the original source diffs and the raw study results.
