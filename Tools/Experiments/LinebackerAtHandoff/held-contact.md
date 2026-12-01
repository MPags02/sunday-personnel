# Forward progress after a linebacker wraps the back

The first trial changes the distance traveled after an ordinary handoff when a named linebacker has already secured the runner behind the line. Both the front and the linebacker use the same handoff time, depth and approach speed. The runner's upfield motion, the linebacker's arrival from his own alignment and their directions determine how much speed remains after the wrap. A back crossing the defender's face can recover ground. A player who escapes the first tackle continues through the existing broken-tackle play.

The NFL tracking examples capture both finishes. Joe Mixon was advancing 0.40 yards per second over the last two frames as Myles Jack moved 2.55 yards per second toward the offensive backfield. First contact was 2.94 yards behind the line and Mixon lost three. Tevin Coleman was moving forward at 4.75 yards per second against Shaq Thompson's opposing 3.15. Coleman gained two after contact 1.59 yards behind the line. Speeds are the longitudinal component, in the offense's direction, measured over 0.2 seconds. [Tracking results and named plays](contact-motion.json) · [NFL competition data](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data)

## Six complete schedules

The runtime froze at `e866edf` after the first three league schedules. The next three seeds were selected before those first results were read. Each arm played 816 games in each group. The linebacker counts below use RB handoffs with more than two yards to go and require the same linebacker to have made first contact and received tackle credit. NFL tracking identifies the nearest defender within 1.5 yards at first contact with recorded tackle or assist credit. Samples of the deepest NFL contacts are small. [Calibration schedules](calibration.json) · [Holdout schedules and individual league results](holdout.json)

| First-contact spot | Calibration, original → trial | Holdout, original → trial | NFL plays ending in loss |
| --- | --- | --- | --- |
| −3 yards | 11/67 → 67/84 | 15/92 → 71/87 | 22/24 |
| −2 yards | 11/382 → 142/368 | 17/421 → 147/394 | 16/39 |
| −1 yard | 9/1,150 → 10/1,191 | 14/1,168 → 17/1,162 | 3/71 |

| Holdout measure | Original | Trial |
| --- | ---: | ---: |
| RB carries | 38,027 | 37,921 |
| Yards per RB carry | 4.397 | 4.338 |
| RB runs of 20+ / 40+ yards | 773 / 130 | 784 / 127 |
| RB rushing touchdowns | 1,105 | 1,080 |
| RB fumbles | 293 | 302 |
| Total points scored | 35,083 | 35,141 |
| Named rushing losses by LB / DT / EDGE | 138 / 1,665 / 867 | 339 / 1,649 / 856 |
| Ordinary primary run stops by LB / DT / EDGE | 15,244 / 3,004 / 1,871 | 15,252 / 3,009 / 1,898 |

The official holdout player boxes include 233 → 227 quarterback rushing touchdowns and 1,338 → 1,307 rushing touchdowns across all players. Quarterbacks recorded 5,752 → 5,758 attempts including kneels and scrambles. Every recorded carry belonged to a listed RB or QB in both arms. Compile `position_boxes.swift` against each runtime and pass the three holdout seeds to reproduce this positional check. [Official box totals](position-boxes.json)

The high-volume RB season remains a separate concern. In the static opening-roster holdout, Leandro Lee led the same league with 2,513 yards on the original schedule and 2,394 on the trial. Those schedules retain each opening roster for every game. The ordinary career replay advances injuries, personnel and development between games.

## Same snap, two outcomes

Across 272 paired games, the first differing play in all 233 changed gamebooks was a secured ordinary linebacker hit at or behind the line. The football participants, first-contact mark and runner's read were identical. Thirty-nine first changes turned a recovery into a loss. Before those first differences or through the end of identical games, 747 missed initial tackles, 829 line-held carries and 211 carries without an identified first contact produced identical plays. The full play sequences in 39 games matched. [First differences and gamebook examples](first-changes.json)

* Piedmont, second-and-ten. Noah Douglas secured Remy Greene three yards behind the line. Greene previously regained the line of scrimmage and now lost one.
* Iron Harbor, second-and-ten. Devon Nash reached Alec Marín at minus one on the cutback. Marín still gained one after the change, compared with two before it.

The early-penetration branch still gives an inside linebacker no independent opportunity to recognize an open gap ahead of the climbing blocker. That remains a separate test for issue 155. This change to held wraps does not settle that question.

## Three seasons with a GM

Atlantic Reach played 51 regular-season games in each of three normal Windows careers. The two candidate careers took the opening depth chart as issued or promoted LB2 Brett Joseph over Diego Carroll. With the promotion, Joseph went from zero to four primary rushing stops for loss, 112 to 137 secured first tackles, and 26 to 28 missed first tackles in his contract year. In week one, Joseph held Walter Andrade at minus two and finished at minus one. Ahmad Fox gained one after another Joseph wrap at minus one. In the default career Carroll stopped Eastgate's Ethan Armstrong at minus two after first contact at minus three. The changed seasons include normal injuries and subsequent differences in calls and opponents' possessions. Three older save copies also kept their prior film, season totals and file hashes after opening on the candidate. [Career and saved-game checks](career-results.json)

A fourth, independently packaged career combined this runtime with the individual tackle-for-loss stat from issue 151. All 51 weekly scores matched the candidate default career. The player and team-season ledgers reconciled to the named plays. The three league rushing-loss totals were 1,097, 1,135 and 1,001. The package reopened each year with the league leaders intact. Ninety native football tests passed across linebacker fits, forward progress, escaped carries, offensive line contact, player health and individual tackle records.

## Reproduce

From this directory, run `python contact_motion.py <nfl-data>` with DuckDB installed. Compile `main.swift` against the original runtime and the trial as described in the [study instructions](README.md). Run each command once per binary and retain the results under the corresponding name.

```sh
./original-study 28501 71318 843917 > original-training.json
./trial-study 28501 71318 843917 > trial-training.json
./original-study 962003 405793 1127017 > original-holdout.json
./trial-study 962003 405793 1127017 > trial-holdout.json
python compare.py seasons original-holdout.json trial-holdout.json
```

Compile `paired.swift` the same way, once per runtime. Pipe each output to a TSV. The comparator checks every finalized event up to each game's first divergent play and asserts that it came from the affected football situation.

```sh
./original-paired 28501 > original.tsv
./trial-paired 28501 > trial.tsv
python compare.py first-play original.tsv trial.tsv
```

Play Atlantic Reach for three seasons with a headless packaged Windows engine. Use a different fresh directory for each career. Each year, the replay reloads the save after its first qualifying linebacker hit and checks the entire box and film.

```powershell
python -B career.py <engine> <fresh-default-career>
python -B career.py <engine> <fresh-depth-career> --raise-joseph
```
